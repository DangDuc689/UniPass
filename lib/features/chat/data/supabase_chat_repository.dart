import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_models.dart';
import 'chat_repository.dart';

/// Cài đặt [ChatRepository] làm việc trực tiếp với Supabase Data API,
/// Realtime Postgres Changes và Storage riêng tư.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this._client, {String? userId})
    : _userIdOverride = userId;

  static const _timeout = Duration(seconds: 12);
  static const _chatBucket = 'unipass-chat-images';
  static const _listingsBucket = 'unipass-listings';
  static const _avatarsBucket = 'unipass-avatars';
  static const _presenceChannelName = 'unipass_presence';

  static SupabaseClient? _sharedClient;
  static String? _sharedUserId;
  static SupabaseChatRepository? _sharedInstance;

  /// Cache instance theo `(client, userId)` để không tạo lại cache ảnh khi chuyển tab.
  static SupabaseChatRepository forClient(
    SupabaseClient client, {
    required String userId,
  }) {
    if (identical(_sharedClient, client) &&
        _sharedUserId == userId &&
        _sharedInstance != null) {
      return _sharedInstance!;
    }
    _sharedClient = client;
    _sharedUserId = userId;
    _sharedInstance = SupabaseChatRepository(client, userId: userId);
    return _sharedInstance!;
  }

  final SupabaseClient _client;
  final String? _userIdOverride;
  final Map<String, Uint8List> _coverCache = {};
  final Map<String, Uint8List> _avatarCache = {};
  final StreamController<void> _localUpdates =
      StreamController<void>.broadcast();
  final StreamController<Set<String>> _onlineController =
      StreamController<Set<String>>.broadcast();
  RealtimeChannel? _presenceChannel;
  bool _presenceDesired = false;
  bool _presenceSubscribed = false;
  Set<String> _onlineUserIds = const {};
  int _channelSequence = 0;

  void _notifyLocalUpdates() {
    if (!_localUpdates.isClosed) {
      _localUpdates.add(null);
    }
  }

  void _emitOnlineUsers(Set<String> next) {
    _onlineUserIds = Set<String>.unmodifiable(next);
    if (!_onlineController.isClosed) {
      _onlineController.add(_onlineUserIds);
    }
  }

  void _syncOnlineUsers() {
    final channel = _presenceChannel;
    if (channel == null) return;
    _emitOnlineUsers(_extractOnlineUserIds(channel));
  }

  Set<String> _extractOnlineUserIds(RealtimeChannel channel) {
    final online = <String>{};
    for (final state in channel.presenceState()) {
      if (state.key.isNotEmpty) {
        online.add(state.key);
      }
      for (final presence in state.presences) {
        final uid = presence.payload['user_id']?.toString();
        if (uid != null && uid.isNotEmpty) {
          online.add(uid);
        }
      }
    }
    return online;
  }

  void _ensurePresenceChannel() {
    if (_presenceChannel != null) return;
    final userId = currentUserId?.trim();
    if (userId == null || userId.isEmpty) return;

    final channel = _client.channel(
      _presenceChannelName,
      opts: RealtimeChannelConfig(key: userId),
    );
    _presenceChannel = channel;
    channel
        .onPresenceSync((_) => _syncOnlineUsers())
        .onPresenceJoin((_) => _syncOnlineUsers())
        .onPresenceLeave((_) => _syncOnlineUsers())
        .subscribe((status, [error]) {
          if (!identical(_presenceChannel, channel)) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            _presenceSubscribed = true;
            _syncOnlineUsers();
            if (_presenceDesired) {
              unawaited(_trackSelf(channel, userId));
            }
          } else if (status == RealtimeSubscribeStatus.closed ||
              status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) {
            _presenceSubscribed = false;
          }
        });
  }

  Future<void> _trackSelf(RealtimeChannel channel, String userId) async {
    try {
      await channel.track({
        'user_id': userId,
        'online_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // Bỏ qua lỗi mạng thoáng qua khi đồng bộ trạng thái hoạt động.
    }
  }

  @override
  String? get currentUserId => _userIdOverride ?? _client.auth.currentUser?.id;

  String _requireUserId() {
    final uid = currentUserId?.trim();
    if (uid == null || uid.isEmpty) {
      throw const ChatPermissionException(
        'Vui lòng đăng nhập lại để sử dụng tin nhắn.',
      );
    }
    return uid;
  }

  @override
  Future<List<ChatConversation>> getConversations() async {
    _requireUserId();
    try {
      final result = await _client
          .rpc<dynamic>('chat_conversations')
          .timeout(_timeout);
      return _parseConversationList(result);
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể tải danh sách hội thoại. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<ChatConversation?> getConversationById(String conversationId) async {
    _requireUserId();
    try {
      final result = await _client
          .rpc<dynamic>(
            'chat_conversation_by_id',
            params: {'target_conversation_id': conversationId},
          )
          .timeout(_timeout);
      final items = _parseConversationList(result);
      return items.isEmpty ? null : items.first;
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể tải thông tin cuộc trò chuyện.',
      );
    }
  }

  @override
  Future<ChatConversation> openOrCreateConversation(
    ChatStartRequest request,
  ) async {
    final buyerId = _requireUserId();
    if (buyerId == request.sellerId) {
      throw const ChatException(
        'Bạn không thể nhắn tin cho tin đăng của chính mình.',
      );
    }

    try {
      String? conversationId = await _findConversationId(
        listingId: request.listingId,
        buyerId: buyerId,
      );

      if (conversationId == null) {
        try {
          final inserted = await _client
              .from('conversations')
              .insert({
                'listing_id': request.listingId,
                'buyer_id': buyerId,
                'seller_id': request.sellerId,
              })
              .select('id')
              .single()
              .timeout(_timeout);
          conversationId = inserted['id']?.toString();
        } on PostgrestException catch (error) {
          // Trường hợp bấm liên tiếp hoặc hai thiết bị cùng tạo cặp (listing_id, buyer_id).
          if (error.code == '23505') {
            conversationId = await _findConversationId(
              listingId: request.listingId,
              buyerId: buyerId,
            );
          } else {
            rethrow;
          }
        }
      }

      if (conversationId == null || conversationId.isEmpty) {
        throw const ChatException('Không thể mở cuộc trò chuyện lúc này.');
      }

      final conversation = await getConversationById(conversationId);
      if (conversation != null) return conversation;

      return ChatConversation(
        id: conversationId,
        listingId: request.listingId,
        buyerId: buyerId,
        sellerId: request.sellerId,
        createdAt: DateTime.now(),
        listingTitle: request.listingTitle,
        listingPrice: request.listingPrice,
        listingPostType: request.listingPostType,
        listingCoverPath: request.listingCoverPath,
        partnerId: request.sellerId,
        partnerName: request.sellerName,
        partnerSchool: request.sellerSchool,
      );
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể mở cuộc trò chuyện. Vui lòng thử lại.',
      );
    }
  }

  Future<String?> _findConversationId({
    required String listingId,
    required String buyerId,
  }) async {
    final row = await _client
        .from('conversations')
        .select('id')
        .eq('listing_id', listingId)
        .eq('buyer_id', buyerId)
        .maybeSingle()
        .timeout(_timeout);
    return row?['id']?.toString();
  }

  @override
  Stream<List<ChatConversation>> watchConversations() {
    late final StreamController<List<ChatConversation>> controller;
    RealtimeChannel? channel;
    StreamSubscription<void>? localSub;
    Timer? debounce;
    var cancelled = false;

    Future<void> emitLatest() async {
      if (cancelled || controller.isClosed) return;
      try {
        final items = await getConversations();
        if (!cancelled && !controller.isClosed) {
          controller.add(items);
        }
      } catch (error, stackTrace) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      }
    }

    void scheduleRefresh() {
      if (cancelled) return;
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 150), emitLatest);
    }

    controller = StreamController<List<ChatConversation>>(
      onListen: () {
        unawaited(emitLatest());
        localSub = _localUpdates.stream.listen((_) => scheduleRefresh());
        final topic = 'unipass_inbox_${++_channelSequence}';
        final userId = currentUserId;
        var nextChannel = _client
            .channel(topic)
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'messages',
              callback: (_) => scheduleRefresh(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'conversations',
              callback: (_) => scheduleRefresh(),
            );
        if (userId != null && userId.isNotEmpty) {
          nextChannel = nextChannel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversation_reads',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => scheduleRefresh(),
          );
        }
        channel = nextChannel.subscribe();
      },
      onCancel: () {
        cancelled = true;
        debounce?.cancel();
        localSub?.cancel();
        localSub = null;
        final activeChannel = channel;
        channel = null;
        if (activeChannel != null) {
          unawaited(_removeChannelSafely(activeChannel));
        }
      },
    );

    return controller.stream;
  }

  @override
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    _requireUserId();
    try {
      final rows = await _client
          .from('messages')
          .select()
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .timeout(_timeout);
      return _sortMessages(rows.map(ChatMessage.fromMap));
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể tải lịch sử tin nhắn. Vui lòng thử lại.',
      );
    }
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    late final StreamController<List<ChatMessage>> controller;
    final byId = <String, ChatMessage>{};
    RealtimeChannel? channel;
    var cancelled = false;

    void emitSorted() {
      if (cancelled || controller.isClosed) return;
      controller.add(_sortMessages(byId.values));
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        unawaited(() async {
          try {
            final initial = await getMessages(conversationId);
            if (cancelled || controller.isClosed) return;
            for (final msg in initial) {
              byId[msg.id] = msg;
            }
            emitSorted();
          } catch (error, stackTrace) {
            if (!cancelled && !controller.isClosed) {
              controller.addError(error, stackTrace);
            }
          }
        }());

        final topic =
            'unipass_messages_${conversationId}_${++_channelSequence}';
        channel = _client
            .channel(topic)
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'messages',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'conversation_id',
                value: conversationId,
              ),
              callback: (payload) {
                if (cancelled || controller.isClosed) return;
                final record = payload.newRecord;
                if (record.isEmpty) return;
                final msg = ChatMessage.fromMap(record);
                if (msg.id.isEmpty) return;
                byId[msg.id] = msg;
                emitSorted();
              },
            )
            .subscribe();
      },
      onCancel: () {
        cancelled = true;
        final activeChannel = channel;
        channel = null;
        if (activeChannel != null) {
          unawaited(_removeChannelSafely(activeChannel));
        }
      },
    );

    return controller.stream;
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String body,
    ChatImage? image,
  }) async {
    final senderId = _requireUserId();
    final preview = ChatMessage.preview(body, image);
    String? uploadedPath;

    try {
      if (image != null) {
        final fileName =
            '${DateTime.now().microsecondsSinceEpoch}.${image.extension}';
        final path = '$conversationId/$senderId/$fileName';
        await _client.storage
            .from(_chatBucket)
            .uploadBinary(
              path,
              image.bytes,
              fileOptions: FileOptions(contentType: image.contentType),
            )
            .timeout(const Duration(seconds: 45));
        uploadedPath = path;
      }
      final row = await _client
          .from('messages')
          .insert({
            'conversation_id': conversationId,
            'sender_id': senderId,
            'body': preview,
            'image_path': ?uploadedPath,
          })
          .select()
          .single()
          .timeout(_timeout);
      _notifyLocalUpdates();
      return ChatMessage.fromMap(row);
    } catch (error) {
      // Chỉ dọn file khi máy chủ xác nhận INSERT thất bại. Timeout có thể
      // xảy ra sau khi tin nhắn đã được ghi thành công.
      if (uploadedPath != null && error is PostgrestException) {
        try {
          await _client.storage
              .from(_chatBucket)
              .remove([uploadedPath])
              .timeout(_timeout);
        } catch (_) {
          // Lỗi dọn tệp không thay thế lỗi gửi ban đầu.
        }
      }
      throw _mapError(
        error,
        fallback: image == null
            ? 'Không thể gửi tin nhắn. Vui lòng thử lại.'
            : 'Không thể gửi ảnh. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<Uint8List> downloadChatImage(String path) async {
    _requireUserId();
    return _client.storage.from(_chatBucket).download(path).timeout(_timeout);
  }

  @override
  Future<void> markConversationRead(String conversationId) async {
    _requireUserId();
    try {
      await _client
          .rpc(
            'mark_conversation_read',
            params: {'target_conversation_id': conversationId},
          )
          .timeout(_timeout);
      _notifyLocalUpdates();
    } catch (error) {
      throw _mapError(error, fallback: 'Không thể cập nhật trạng thái đã đọc.');
    }
  }

  @override
  Stream<Set<String>> watchOnlineUserIds() {
    late final StreamController<Set<String>> controller;
    StreamSubscription<Set<String>>? sub;

    controller = StreamController<Set<String>>(
      onListen: () {
        controller.add(_onlineUserIds);
        sub = _onlineController.stream.listen((next) {
          if (!controller.isClosed) controller.add(next);
        });
        _ensurePresenceChannel();
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> setPresenceOnline(bool online) async {
    _presenceDesired = online;
    final userId = currentUserId?.trim();
    if (online) {
      if (userId == null || userId.isEmpty) return;
      _ensurePresenceChannel();
      final channel = _presenceChannel;
      if (channel != null && _presenceSubscribed) {
        await _trackSelf(channel, userId);
      }
      return;
    }

    _presenceSubscribed = false;
    final channel = _presenceChannel;
    _presenceChannel = null;
    if (channel != null) {
      try {
        await channel.untrack();
      } catch (_) {}
      await _removeChannelSafely(channel);
    }
  }

  @override
  Future<Uint8List?> downloadListingCover(String path) =>
      _downloadCached(_listingsBucket, path, _coverCache);

  @override
  Future<Uint8List?> downloadPartnerAvatar(String path) =>
      _downloadCached(_avatarsBucket, path, _avatarCache);

  Future<Uint8List?> _downloadCached(
    String bucket,
    String path,
    Map<String, Uint8List> cache,
  ) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('assets/')) {
      return null;
    }

    final cached = cache[trimmed];
    if (cached != null && cached.isNotEmpty) return cached;

    try {
      final bytes = await _client.storage
          .from(bucket)
          .download(trimmed)
          .timeout(_timeout);
      if (bytes.isNotEmpty) {
        cache[trimmed] = bytes;
        return bytes;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _removeChannelSafely(RealtimeChannel channel) async {
    try {
      await _client.removeChannel(channel);
    } catch (_) {}
  }

  List<ChatConversation> _parseConversationList(dynamic result) {
    if (result is! List) return const [];
    final items = <ChatConversation>[];
    for (final raw in result) {
      if (raw is Map<String, dynamic>) {
        items.add(ChatConversation.fromMap(raw));
      } else if (raw is Map) {
        items.add(ChatConversation.fromMap(Map<String, dynamic>.from(raw)));
      }
    }
    return List<ChatConversation>.unmodifiable(items);
  }

  List<ChatMessage> _sortMessages(Iterable<ChatMessage> source) {
    final list = source.toList()
      ..sort((a, b) {
        final byTime = a.createdAt.compareTo(b.createdAt);
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });
    return List<ChatMessage>.unmodifiable(list);
  }

  ChatException _mapError(Object error, {required String fallback}) {
    if (error is ChatException) return error;
    if (kDebugMode) {
      debugPrint('SupabaseChatRepository error: $error');
    }
    if (error is SocketException || error is TimeoutException) {
      return const ChatException(
        'Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại.',
      );
    }
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return const ChatPermissionException(
          'Bạn không có quyền thực hiện thao tác này hoặc tài khoản đang bị khóa.',
        );
      }
      if (error.code == '23514') {
        return const ChatException('Nội dung tin nhắn không hợp lệ.');
      }
      return ChatException(fallback);
    }
    return ChatException(fallback);
  }
}
