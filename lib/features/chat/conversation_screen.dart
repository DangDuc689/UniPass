import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'data/chat_repository.dart';
import 'logic/chat_formatters.dart';
import 'logic/chat_suggestions.dart';
import 'models/chat_models.dart';
import 'widgets/chat_photo.dart';
import 'widgets/chat_suggestions_bar.dart';
import 'widgets/message_image.dart';

/// Màn hình Trò chuyện 1-1 theo bố cục thiết kế màn 10 và màn 11 (khi tin đã bán).
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversation,
    required this.repository,
    this.nowProvider,
    this.pickImage,
  });

  final ChatConversation conversation;
  final ChatRepository repository;
  final DateTime Function()? nowProvider;
  final Future<ChatImage?> Function()? pickImage;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  late ChatConversation _conversation;
  StreamSubscription<List<ChatMessage>>? _messagesSub;
  StreamSubscription<List<ChatConversation>>? _conversationSub;
  StreamSubscription<Set<String>>? _onlineSub;

  List<ChatMessage> _messages = const [];
  Set<String> _onlineUserIds = const {};
  final Map<String, ChatMessage> _sentCache = {};
  bool _isLoading = true;
  bool _isSending = false;
  bool _isPicking = false;
  ChatImage? _attachment;
  bool _isPermissionDenied = false;

  /// Lỗi quyền đến từ luồng hội thoại hoặc lúc gửi, chỉ dùng để ẩn gợi ý.
  bool _suggestionsDenied = false;
  bool _suggestionsExpanded = false;
  bool _hasLoadedMessages = false;
  bool _markedInitialRead = false;
  String? _lastMarkedMessageId;
  String? _errorMessage;
  String? _sendErrorMessage;

  @override
  void initState() {
    super.initState();
    _conversation = widget.conversation;
    _subscribeMessages();
    _subscribeConversationMetadata();
    _subscribeOnlinePresence();
    unawaited(_markAsRead());
    _inputController.addListener(_onInputChanged);
  }

  @override
  void didUpdateWidget(covariant ConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id ||
        !identical(oldWidget.repository, widget.repository)) {
      _conversation = widget.conversation;
      _attachment = null;
      _isPicking = false;
      _isSending = false;
      _inputController.clear();
      _sentCache.clear();
      _messages = const [];
      _onlineUserIds = const {};
      _isLoading = true;
      _isPermissionDenied = false;
      _suggestionsDenied = false;
      _suggestionsExpanded = false;
      _hasLoadedMessages = false;
      _markedInitialRead = false;
      _lastMarkedMessageId = null;
      _errorMessage = null;
      _sendErrorMessage = null;
      _messagesSub?.cancel();
      _conversationSub?.cancel();
      _onlineSub?.cancel();
      _subscribeMessages();
      _subscribeConversationMetadata();
      _subscribeOnlinePresence();
      unawaited(_markAsRead());
    }
  }

  @override
  void dispose() {
    _messagesSub?.cancel();
    _conversationSub?.cancel();
    _onlineSub?.cancel();
    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    setState(() {});
  }

  Future<void> _markAsRead({String? latestIncomingMessageId}) async {
    if (_isPermissionDenied) return;
    if (latestIncomingMessageId != null) {
      if (_lastMarkedMessageId == latestIncomingMessageId) return;
      _lastMarkedMessageId = latestIncomingMessageId;
    } else {
      if (_markedInitialRead) return;
      _markedInitialRead = true;
    }

    try {
      await widget.repository.markConversationRead(_conversation.id);
    } catch (_) {
      // Không làm gián đoạn trải nghiệm nhắn tin nếu lỗi mạng thoáng qua.
    }
  }

  void _subscribeMessages() {
    _messagesSub?.cancel();
    _messagesSub = widget.repository
        .watchMessages(_conversation.id)
        .listen(
          (incoming) {
            if (!mounted) return;
            final merged = _mergeMessages(incoming);
            final hadNew = merged.length != _messages.length;
            setState(() {
              _messages = merged;
              _isLoading = false;
              _hasLoadedMessages = true;
              _isPermissionDenied = false;
              _errorMessage = null;
            });
            final currentUserId = widget.repository.currentUserId;
            for (final msg in merged.reversed) {
              if (msg.senderId != currentUserId) {
                unawaited(_markAsRead(latestIncomingMessageId: msg.id));
                break;
              }
            }
            if (hadNew) {
              _scrollToBottom();
            }
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _isPermissionDenied = error is ChatPermissionException;
              _errorMessage = error is ChatException
                  ? error.message
                  : 'Không thể tải tin nhắn. Vui lòng thử lại.';
            });
          },
        );
  }

  void _subscribeOnlinePresence() {
    _onlineSub?.cancel();
    _onlineSub = widget.repository.watchOnlineUserIds().listen(
      (onlineIds) {
        if (!mounted) return;
        setState(() => _onlineUserIds = onlineIds);
      },
      onError: (_) {
        // Bỏ qua lỗi phụ từ kênh trạng thái hoạt động.
      },
    );
  }

  void _subscribeConversationMetadata() {
    _conversationSub?.cancel();
    _conversationSub = widget.repository.watchConversations().listen(
      (items) {
        if (!mounted) return;
        for (final item in items) {
          if (item.id == _conversation.id) {
            setState(() {
              _conversation = item;
              _suggestionsDenied = false;
            });
            break;
          }
        }
      },
      onError: (Object error) {
        // Bỏ qua lỗi phụ từ stream hộp thư để không che mất lỗi/nội dung chat chính.
        if (mounted && error is ChatPermissionException) {
          setState(() => _suggestionsDenied = true);
        }
      },
    );
  }

  List<ChatMessage> _mergeMessages(List<ChatMessage> incoming) {
    final byId = <String, ChatMessage>{};
    for (final msg in incoming) {
      byId[msg.id] = msg;
      _sentCache.remove(msg.id);
    }
    for (final entry in _sentCache.entries) {
      byId.putIfAbsent(entry.key, () => entry.value);
    }
    final list = byId.values.toList()
      ..sort((a, b) {
        final byTime = a.createdAt.compareTo(b.createdAt);
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });
    return List<ChatMessage>.unmodifiable(list);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<ChatImage?> _pickFromGallery() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    if (await file.length() > ChatImage.maxBytes) {
      throw const ChatException('Ảnh vượt quá 5 MB. Hãy chọn ảnh nhỏ hơn.');
    }
    return ChatImage(await file.readAsBytes());
  }

  Future<void> _chooseImage() async {
    final id = _conversation.id;
    final repo = widget.repository;
    bool stillHere() =>
        mounted && id == _conversation.id && identical(repo, widget.repository);
    setState(() => _isPicking = true);
    try {
      final image = await (widget.pickImage ?? _pickFromGallery)();
      if (!stillHere() || image == null) return;
      setState(() {
        _attachment = image;
        _sendErrorMessage = null;
      });
    } catch (error) {
      if (!mounted || !stillHere()) return;
      final message = error is ChatException
          ? error.message
          : 'Không thể chọn ảnh. Vui lòng kiểm tra quyền truy cập thư viện.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (stillHere()) setState(() => _isPicking = false);
    }
  }

  Future<void> _handleSend() async {
    final text = _inputController.text.trim();
    if ((text.isEmpty && _attachment == null) ||
        _isPicking ||
        _isSending ||
        _isPermissionDenied) {
      return;
    }
    final id = _conversation.id;
    final repo = widget.repository;

    setState(() {
      _isSending = true;
      _sendErrorMessage = null;
    });
    try {
      final sent = await repo.sendMessage(
        conversationId: id,
        body: text,
        image: _attachment,
      );
      if (!mounted ||
          id != _conversation.id ||
          !identical(repo, widget.repository)) {
        return;
      }
      _sentCache[sent.id] = sent;
      setState(() {
        _messages = _mergeMessages(_messages);
        _isSending = false;
        _sendErrorMessage = null;
        _attachment = null;
        _inputController.clear();
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted ||
          id != _conversation.id ||
          !identical(repo, widget.repository)) {
        return;
      }
      final message = error is ChatException
          ? error.message
          : 'Không thể gửi tin nhắn. Vui lòng thử lại.';
      setState(() {
        _isSending = false;
        _sendErrorMessage = message;
        if (error is ChatPermissionException) _suggestionsDenied = true;
      });
    }
  }

  /// Tách khỏi `canSend` vì gợi ý phải hiện cả khi ô nhập còn trống.
  bool get _canSuggest =>
      (_hasLoadedMessages || _messages.isNotEmpty) &&
      !_isPermissionDenied &&
      !_suggestionsDenied &&
      !_conversation.isSold &&
      !_conversation.isRemoved &&
      !_conversation.listingIsHidden;

  void _toggleSuggestions() {
    final atBottom =
        _scrollController.hasClients &&
        _scrollController.position.extentAfter < 1;
    setState(() => _suggestionsExpanded = !_suggestionsExpanded);
    // Hàng chip cao hơn làm khung tin thấp lại, giữ tin cuối trong tầm nhìn.
    if (atBottom) _scrollToBottom();
  }

  void _applySuggestion(String suggestion) {
    final text = appendChatSuggestion(_inputController.text, suggestion);
    _inputController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = _canSuggest
        ? chatSuggestionsFor(_conversation, widget.repository.currentUserId)
        : const <String>[];
    final canSend =
        (_inputController.text.trim().isNotEmpty || _attachment != null) &&
        !_isPicking &&
        !_isSending &&
        !_isPermissionDenied;
    // Máy nhỏ hoặc chữ lớn lúc mở bàn phím: thu ô nhập để nhường chỗ cho gợi ý.
    final freeHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final isCramped = freeHeight < MediaQuery.textScalerOf(context).scale(480);
    final inputLines = suggestions.isNotEmpty && isCramped ? 2 : 4;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 0,
        title: Row(
          children: [
            ChatAvatar(
              name: _conversation.partnerName,
              avatarPath: _conversation.partnerAvatarPath,
              repository: widget.repository,
              radius: 20,
              isOnline: _onlineUserIds.contains(_conversation.partnerId),
              statusDotKey: const Key('chat_presence_dot'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _conversation.partnerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: chatTextPrimary,
                    ),
                  ),
                  if (_conversation.partnerSchool != null &&
                      _conversation.partnerSchool!.trim().isNotEmpty)
                    Text(
                      _conversation.partnerSchool!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: chatTextMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: const Divider(height: 1, color: chatDivider),
        ),
      ),
      body: Column(
        children: [
          _PinnedListingBanner(
            conversation: _conversation,
            repository: widget.repository,
          ),
          Expanded(child: _buildMessagesArea()),
          if (!_isPermissionDenied && _attachment != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      _attachment!.bytes,
                      key: const Key('chat_image_preview'),
                      width: 60,
                      height: 60,
                      cacheWidth: 160,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(_isSending ? 'Đang gửi ảnh…' : 'Ảnh đính kèm'),
                  ),
                  IconButton(
                    tooltip: 'Bỏ ảnh',
                    onPressed: _isSending || _isPicking
                        ? null
                        : () => setState(() {
                            _attachment = null;
                            _sendErrorMessage = null;
                          }),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          if (!_isPermissionDenied && _sendErrorMessage != null)
            _buildSendErrorBanner(_sendErrorMessage!),
          if (suggestions.isNotEmpty)
            ChatSuggestionsBar(
              // Hội thoại hoặc tài khoản khác thì cuộn lại từ câu đầu.
              key: ValueKey((_conversation.id, widget.repository)),
              suggestions: suggestions,
              expanded: _messages.isEmpty || _suggestionsExpanded,
              onSelected: _isPicking || _isSending ? null : _applySuggestion,
              onToggle: _messages.isEmpty ? null : _toggleSuggestions,
            ),
          if (!_isPermissionDenied) _buildComposer(canSend, inputLines),
        ],
      ),
    );
  }

  Widget _buildMessagesArea() {
    if (_isLoading && _messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: chatBrandPrimary),
      );
    }

    if (_errorMessage != null && _messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isPermissionDenied
                      ? Icons.lock_outline
                      : Icons.error_outline,
                  size: 40,
                  color: chatTextMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: chatTextPrimary),
                ),
                if (!_isPermissionDenied) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _isLoading = true;
                        _errorMessage = null;
                      });
                      _subscribeMessages();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: chatBrandPrimary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Thử lại'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final currentUserId = widget.repository.currentUserId;
    final now = widget.nowProvider?.call();
    final soldNotice = _conversation.isSold
        ? '${_conversation.sellerDisplayNameFor(currentUserId)} đã đánh dấu tin này là đã bán.'
        : null;

    if (_messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                size: 40,
                color: chatBrandPrimary,
              ),
              const SizedBox(height: 12),
              Text(
                'Hãy gửi lời chào để hỏi thêm về "${_conversation.listingTitle}" '
                'và hẹn gặp xem đồ trực tiếp.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.45,
                  color: chatTextMuted,
                ),
              ),
              if (soldNotice != null) ...[
                const SizedBox(height: 20),
                _SystemSoldNotice(text: soldNotice),
              ],
            ],
          ),
        ),
      );
    }

    final totalCount = _messages.length + (soldNotice == null ? 0 : 1);

    return ListView.builder(
      controller: _scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      itemCount: totalCount,
      itemBuilder: (context, index) {
        if (soldNotice != null && index == _messages.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: _SystemSoldNotice(text: soldNotice),
          );
        }

        final message = _messages[index];
        final prev = index > 0 ? _messages[index - 1] : null;
        final next = index + 1 < _messages.length ? _messages[index + 1] : null;

        final showDayHeader =
            prev == null ||
            !isSameCalendarDay(prev.createdAt, message.createdAt) ||
            message.createdAt.difference(prev.createdAt).inMinutes >= 30;
        final isMine = message.senderId == currentUserId;
        final showTimestamp =
            next == null ||
            next.senderId != message.senderId ||
            !isSameCalendarDay(message.createdAt, next.createdAt) ||
            next.createdAt.difference(message.createdAt).inMinutes >= 5;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDayHeader)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : 12, bottom: 12),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F5F4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      formatMessageDayHeader(message.createdAt, now: now),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: chatTextMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            _MessageBubble(
              message: message,
              repository: widget.repository,
              isMine: isMine,
              showTimestamp: showTimestamp,
            ),
            SizedBox(height: showTimestamp ? 12 : 4),
          ],
        );
      },
    );
  }

  Widget _buildSendErrorBanner(String message) {
    return Container(
      key: const Key('chat_send_error_banner'),
      decoration: const BoxDecoration(
        color: Color(0xFFFDECEC),
        border: Border(top: BorderSide(color: Color(0xFFF5C2C2))),
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: Color(0xFFA62626)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF7A1C1C)),
            ),
          ),
          TextButton(
            onPressed: _isSending ? null : _handleSend,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFA62626),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 32),
            ),
            child: const Text(
              'Thử lại',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Đóng thông báo lỗi',
            icon: const Icon(Icons.close, size: 18, color: Color(0xFF7A1C1C)),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: () => setState(() => _sendErrorMessage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(bool canSend, int inputLines) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: chatDivider)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              key: const Key('chat_pick_image'),
              tooltip: _attachment == null ? 'Chọn ảnh' : 'Đổi ảnh',
              color: chatBrandPrimary,
              icon: const Icon(Icons.image_outlined),
              onPressed: _isSending || _isPicking ? null : _chooseImage,
            ),
            Expanded(
              child: TextField(
                key: const Key('chat_message_input'),
                readOnly: _isSending,
                controller: _inputController,
                minLines: 1,
                maxLines: inputLines,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  if (canSend) _handleSend();
                },
                decoration: InputDecoration(
                  hintText: _attachment == null
                      ? 'Nhập tin nhắn...'
                      : 'Thêm chú thích...',
                  hintStyle: const TextStyle(color: chatTextMuted),
                  filled: true,
                  fillColor: const Color(0xFFF0F6F4),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              enabled: canSend,
              label: 'Gửi tin nhắn',
              child: Material(
                color: canSend ? chatBrandPrimary : const Color(0xFFBFD3CE),
                shape: const CircleBorder(),
                child: InkWell(
                  key: const Key('chat_send_button'),
                  customBorder: const CircleBorder(),
                  onTap: canSend ? _handleSend : null,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedListingBanner extends StatelessWidget {
  const _PinnedListingBanner({
    required this.conversation,
    required this.repository,
  });

  final ChatConversation conversation;
  final ChatRepository repository;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('chat_pinned_listing_banner'),
      decoration: const BoxDecoration(
        color: Color(0xFFF4FBF9),
        border: Border(bottom: BorderSide(color: chatDivider)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          ChatListingThumbnail(
            coverPath: conversation.listingCoverPath,
            repository: repository,
            size: 48,
            borderRadius: 10,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  conversation.listingTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: chatTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      formatChatPrice(conversation.listingPrice),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: chatBrandPrimary,
                      ),
                    ),
                    if (conversation.listingSaleStatus != ChatSaleStatus.active)
                      ChatStatusChip(status: conversation.listingSaleStatus),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.repository,
    required this.isMine,
    required this.showTimestamp,
  });

  final ChatMessage message;
  final ChatRepository repository;
  final bool isMine;
  final bool showTimestamp;

  @override
  Widget build(BuildContext context) {
    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.74;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMine ? 16 : 4),
      bottomRight: Radius.circular(isMine ? 4 : 16),
    );

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: maxBubbleWidth),
            decoration: BoxDecoration(
              color: isMine ? chatBrandPrimary : chatMintFill,
              borderRadius: radius,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.imagePath case final path?)
                  MessageImage(
                    key: ValueKey(path),
                    path: path,
                    repository: repository,
                  ),
                if (message.caption.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      message.caption,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.4,
                        color: isMine ? Colors.white : chatTextPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (showTimestamp) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                formatMessageClock(message.createdAt),
                style: const TextStyle(fontSize: 11, color: chatTextMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SystemSoldNotice extends StatelessWidget {
  const _SystemSoldNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        text,
        key: const Key('chat_sold_notice'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          color: chatTextMuted,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
