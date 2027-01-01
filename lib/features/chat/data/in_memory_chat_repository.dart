import 'dart:async';
import 'dart:typed_data';

import '../models/chat_models.dart';
import 'chat_repository.dart';

/// Thông tin người dùng mẫu dùng trong [InMemoryChatStore].
class InMemoryChatUser {
  const InMemoryChatUser({
    required this.id,
    required this.displayName,
    this.school,
    this.avatarPath,
    this.isLocked = false,
  });

  final String id;
  final String displayName;
  final String? school;
  final String? avatarPath;
  final bool isLocked;
}

/// Thông tin bài đăng mẫu dùng trong [InMemoryChatStore].
class InMemoryChatListing {
  const InMemoryChatListing({
    required this.id,
    required this.title,
    required this.price,
    required this.ownerId,
    this.postType = ChatPostType.sell,
    this.saleStatus = ChatSaleStatus.active,
    this.isHiddenByAdmin = false,
    this.coverPath,
  });

  final String id;
  final String title;
  final int price;
  final String ownerId;
  final ChatPostType postType;
  final ChatSaleStatus saleStatus;
  final bool isHiddenByAdmin;
  final String? coverPath;

  InMemoryChatListing copyWith({
    ChatSaleStatus? saleStatus,
    bool? isHiddenByAdmin,
  }) {
    return InMemoryChatListing(
      id: id,
      title: title,
      price: price,
      ownerId: ownerId,
      postType: postType,
      saleStatus: saleStatus ?? this.saleStatus,
      isHiddenByAdmin: isHiddenByAdmin ?? this.isHiddenByAdmin,
      coverPath: coverPath,
    );
  }
}

class _RawConversation {
  const _RawConversation({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.sellerId,
    required this.createdAt,
  });

  final String id;
  final String listingId;
  final String buyerId;
  final String sellerId;
  final DateTime createdAt;
}

/// Kho dữ liệu dùng chung cho nhiều phiên [InMemoryChatRepository] mô phỏng
/// hai tài khoản nhắn tin thời gian thực, kiểm tra quyền ngoài cuộc và giữ
/// lịch sử sau khi bài đăng chuyển sang Đã bán.
class InMemoryChatStore {
  InMemoryChatStore({
    Map<String, InMemoryChatUser>? users,
    Map<String, InMemoryChatListing>? listings,
    DateTime Function()? clock,
  }) : _users = Map<String, InMemoryChatUser>.from(users ?? const {}),
       _listings = Map<String, InMemoryChatListing>.from(listings ?? const {}),
       _clock = clock ?? DateTime.now;

  final Map<String, InMemoryChatUser> _users;
  final Map<String, InMemoryChatListing> _listings;
  final List<_RawConversation> _conversations = [];
  final Map<String, List<ChatMessage>> _messagesByConversation = {};
  final Map<String, Uint8List> _images = {};
  final Map<String, DateTime> _lastReadByKey = {};
  final Set<String> _onlineUserIds = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final DateTime Function() _clock;
  int _conversationSeq = 0;
  int _messageSeq = 0;

  Stream<void> get changes => _changes.stream;

  void upsertUser(InMemoryChatUser user) {
    _users[user.id] = user;
    _notify();
  }

  void upsertListing(InMemoryChatListing listing) {
    _listings[listing.id] = listing;
    _notify();
  }

  void updateListingSaleStatus(String listingId, ChatSaleStatus saleStatus) {
    final existing = _listings[listingId];
    if (existing == null) return;
    _listings[listingId] = existing.copyWith(saleStatus: saleStatus);
    _notify();
  }

  void setListingHidden(String listingId, bool isHidden) {
    final existing = _listings[listingId];
    if (existing == null) return;
    _listings[listingId] = existing.copyWith(isHiddenByAdmin: isHidden);
    _notify();
  }

  /// Cập nhật trạng thái hoạt động (online/offline) để kiểm thử chấm trạng thái.
  void setUserOnline(String userId, bool online) {
    final changed = online
        ? _onlineUserIds.add(userId)
        : _onlineUserIds.remove(userId);
    if (changed) _notify();
  }

  /// Tạo sẵn hội thoại để phục vụ seed dữ liệu kiểm thử.
  String seedConversation({
    required String listingId,
    required String buyerId,
    required String sellerId,
    DateTime? createdAt,
  }) {
    final existing = _findRaw(listingId: listingId, buyerId: buyerId);
    if (existing != null) return existing.id;
    final id = 'conv_${++_conversationSeq}';
    _conversations.add(
      _RawConversation(
        id: id,
        listingId: listingId,
        buyerId: buyerId,
        sellerId: sellerId,
        createdAt: createdAt ?? _clock(),
      ),
    );
    _messagesByConversation[id] = [];
    _notify();
    return id;
  }

  /// Ghi sẵn tin nhắn để phục vụ seed dữ liệu kiểm thử.
  ChatMessage seedMessage({
    required String conversationId,
    required String senderId,
    required String body,
    String? imagePath,
    DateTime? createdAt,
  }) {
    final message = ChatMessage(
      id: 'msg_${++_messageSeq}',
      conversationId: conversationId,
      senderId: senderId,
      body: body,
      imagePath: imagePath,
      createdAt: createdAt ?? _clock(),
    );
    _messagesByConversation.putIfAbsent(conversationId, () => []).add(message);
    _notify();
    return message;
  }

  _RawConversation? _findRaw({
    required String listingId,
    required String buyerId,
  }) {
    for (final item in _conversations) {
      if (item.listingId == listingId && item.buyerId == buyerId) {
        return item;
      }
    }
    return null;
  }

  _RawConversation? _getRawById(String conversationId) {
    for (final item in _conversations) {
      if (item.id == conversationId) return item;
    }
    return null;
  }

  ChatConversation _materialize(_RawConversation raw, String viewerId) {
    final listing = _listings[raw.listingId];
    final partnerId = raw.buyerId == viewerId ? raw.sellerId : raw.buyerId;
    final partner = _users[partnerId];
    final msgs = _messagesByConversation[raw.id] ?? const [];
    final sorted = List<ChatMessage>.from(msgs)
      ..sort((a, b) {
        final byTime = a.createdAt.compareTo(b.createdAt);
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });
    final last = sorted.isEmpty ? null : sorted.last;
    final lastRead = _lastReadByKey['${raw.id}:$viewerId'];
    final unreadCount = sorted
        .where(
          (msg) =>
              msg.senderId != viewerId &&
              (lastRead == null || msg.createdAt.isAfter(lastRead)),
        )
        .length;
    final coverPath =
        listing != null &&
            (!listing.isHiddenByAdmin || listing.ownerId == viewerId)
        ? listing.coverPath
        : null;

    return ChatConversation(
      id: raw.id,
      listingId: raw.listingId,
      buyerId: raw.buyerId,
      sellerId: raw.sellerId,
      createdAt: raw.createdAt,
      listingTitle: listing?.title ?? 'Bài đăng',
      listingPrice: listing?.price ?? 0,
      listingPostType: listing?.postType ?? ChatPostType.sell,
      listingSaleStatus: listing?.saleStatus ?? ChatSaleStatus.active,
      listingIsHidden: listing?.isHiddenByAdmin ?? false,
      listingCoverPath: coverPath,
      partnerId: partnerId,
      partnerName: partner?.displayName ?? 'Sinh viên',
      partnerSchool: partner?.school,
      partnerAvatarPath: partner?.avatarPath,
      lastMessageBody: last?.body,
      lastMessageSenderId: last?.senderId,
      lastMessageAt: last?.createdAt,
      unreadCount: unreadCount,
    );
  }

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  Future<void> dispose() => _changes.close();
}

/// Cài đặt [ChatRepository] trong bộ nhớ phục vụ kiểm thử hai phiên và chạy mẫu.
class InMemoryChatRepository implements ChatRepository {
  InMemoryChatRepository({
    required this._store,
    required this._currentUserId,
    this.failNextSend = false,
    this.failNextSendMessage = 'Không thể gửi tin nhắn. Vui lòng thử lại.',
  });

  final InMemoryChatStore _store;
  final String _currentUserId;

  /// Cho phép mô phỏng lỗi gửi để kiểm thử trạng thái giữ nội dung và thử lại.
  bool failNextSend;
  String failNextSendMessage;

  @override
  String? get currentUserId => _currentUserId;

  InMemoryChatUser? get _currentUser => _store._users[_currentUserId];

  void _ensureActiveStudent() {
    if (_currentUser?.isLocked == true) {
      throw const ChatPermissionException(
        'Tài khoản của bạn đang bị khóa nên không thể nhắn tin.',
      );
    }
  }

  @override
  Future<List<ChatConversation>> getConversations() async {
    _ensureActiveStudent();
    final items =
        [
          for (final raw in _store._conversations)
            if (raw.buyerId == _currentUserId || raw.sellerId == _currentUserId)
              _store._materialize(raw, _currentUserId),
        ]..sort((a, b) {
          final byTime = b.activityAt.compareTo(a.activityAt);
          if (byTime != 0) return byTime;
          return a.id.compareTo(b.id);
        });
    return List<ChatConversation>.unmodifiable(items);
  }

  @override
  Future<ChatConversation?> getConversationById(String conversationId) async {
    _ensureActiveStudent();
    final raw = _store._getRawById(conversationId);
    if (raw == null) return null;
    if (raw.buyerId != _currentUserId && raw.sellerId != _currentUserId) {
      return null;
    }
    return _store._materialize(raw, _currentUserId);
  }

  @override
  Future<ChatConversation> openOrCreateConversation(
    ChatStartRequest request,
  ) async {
    _ensureActiveStudent();
    if (_currentUserId == request.sellerId) {
      throw const ChatException(
        'Bạn không thể nhắn tin cho tin đăng của chính mình.',
      );
    }

    final existing = _store._findRaw(
      listingId: request.listingId,
      buyerId: _currentUserId,
    );
    if (existing != null) {
      return _store._materialize(existing, _currentUserId);
    }

    final listing = _store._listings[request.listingId];
    if (listing != null &&
        (listing.isHiddenByAdmin ||
            listing.saleStatus != ChatSaleStatus.active ||
            listing.ownerId != request.sellerId)) {
      throw const ChatException(
        'Bài đăng này hiện không còn nhận tin nhắn mới.',
      );
    }

    _store._users.putIfAbsent(
      request.sellerId,
      () => InMemoryChatUser(
        id: request.sellerId,
        displayName: request.sellerName,
        school: request.sellerSchool,
      ),
    );
    _store._listings.putIfAbsent(
      request.listingId,
      () => InMemoryChatListing(
        id: request.listingId,
        title: request.listingTitle,
        price: request.listingPrice,
        ownerId: request.sellerId,
        postType: request.listingPostType,
        coverPath: request.listingCoverPath,
      ),
    );

    final id = _store.seedConversation(
      listingId: request.listingId,
      buyerId: _currentUserId,
      sellerId: request.sellerId,
    );
    return _store._materialize(_store._getRawById(id)!, _currentUserId);
  }

  @override
  Stream<List<ChatConversation>> watchConversations() {
    late final StreamController<List<ChatConversation>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      if (controller.isClosed) return;
      try {
        controller.add(await getConversations());
      } catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<ChatConversation>>(
      onListen: () {
        unawaited(emit());
        sub = _store.changes.listen((_) => unawaited(emit()));
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    _ensureActiveStudent();
    final raw = _store._getRawById(conversationId);
    if (raw == null ||
        (raw.buyerId != _currentUserId && raw.sellerId != _currentUserId)) {
      throw const ChatPermissionException();
    }
    final msgs =
        List<ChatMessage>.from(
          _store._messagesByConversation[conversationId] ?? const [],
        )..sort((a, b) {
          final byTime = a.createdAt.compareTo(b.createdAt);
          if (byTime != 0) return byTime;
          return a.id.compareTo(b.id);
        });
    return List<ChatMessage>.unmodifiable(msgs);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    late final StreamController<List<ChatMessage>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      if (controller.isClosed) return;
      try {
        controller.add(await getMessages(conversationId));
      } catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        unawaited(emit());
        sub = _store.changes.listen((_) => unawaited(emit()));
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String body,
    ChatImage? image,
  }) async {
    _ensureActiveStudent();
    final preview = ChatMessage.preview(body, image);
    final raw = _store._getRawById(conversationId);
    if (raw == null ||
        (raw.buyerId != _currentUserId && raw.sellerId != _currentUserId)) {
      throw const ChatPermissionException();
    }
    if (failNextSend) {
      failNextSend = false;
      throw ChatException(failNextSendMessage);
    }

    String? path;
    if (image != null) {
      path =
          '$conversationId/$_currentUserId/${_store._messageSeq}.${image.extension}';
      _store._images[path] = image.bytes;
    }
    return _store.seedMessage(
      conversationId: conversationId,
      senderId: _currentUserId,
      body: preview,
      imagePath: path,
    );
  }

  @override
  Future<Uint8List> downloadChatImage(String path) async {
    final messages = await getMessages(path.split('/').first);
    if (!messages.any((m) => m.imagePath == path)) {
      throw const ChatPermissionException();
    }
    return _store._images[path]!;
  }

  @override
  Future<void> markConversationRead(String conversationId) async {
    _ensureActiveStudent();
    final raw = _store._getRawById(conversationId);
    if (raw == null ||
        (raw.buyerId != _currentUserId && raw.sellerId != _currentUserId)) {
      throw const ChatPermissionException();
    }
    final msgs = _store._messagesByConversation[conversationId] ?? const [];
    var readAt = _store._clock();
    for (final msg in msgs) {
      if (msg.createdAt.isAfter(readAt)) {
        readAt = msg.createdAt;
      }
    }
    final key = '$conversationId:$_currentUserId';
    final existing = _store._lastReadByKey[key];
    if (existing == null || readAt.isAfter(existing)) {
      _store._lastReadByKey[key] = readAt;
      _store._notify();
    }
  }

  @override
  Stream<Set<String>> watchOnlineUserIds() {
    late final StreamController<Set<String>> controller;
    StreamSubscription<void>? sub;

    void emit() {
      if (!controller.isClosed) {
        controller.add(Set<String>.unmodifiable(_store._onlineUserIds));
      }
    }

    controller = StreamController<Set<String>>(
      onListen: () {
        emit();
        sub = _store.changes.listen((_) => emit());
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> setPresenceOnline(bool online) async {
    _store.setUserOnline(_currentUserId, online);
  }

  @override
  Future<Uint8List?> downloadListingCover(String path) async => null;

  @override
  Future<Uint8List?> downloadPartnerAvatar(String path) async => null;
}
