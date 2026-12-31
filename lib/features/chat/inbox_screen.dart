import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/auth_gate.dart';
import '../../shared/widgets/empty_state.dart';
import 'conversation_screen.dart';
import 'data/chat_repository.dart';
import 'data/supabase_chat_repository.dart';
import 'logic/chat_formatters.dart';
import 'models/chat_models.dart';
import 'widgets/chat_photo.dart';

/// Tab Tin nhắn hiển thị danh sách hội thoại của sinh viên đang đăng nhập
/// theo bố cục thiết kế màn 09.
class InboxScreen extends StatefulWidget {
  const InboxScreen({
    super.key,
    this.repository,
    this.nowProvider,
    this.onOpenConversation,
  });

  final ChatRepository? repository;
  final DateTime Function()? nowProvider;
  final void Function(BuildContext context, ChatConversation conversation)?
  onOpenConversation;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  ChatRepository? _repository;
  StreamSubscription<List<ChatConversation>>? _subscription;
  StreamSubscription<Set<String>>? _onlineSub;
  List<ChatConversation> _conversations = const [];
  Set<String> _onlineUserIds = const {};
  bool _isLoading = false;
  bool _hasResolvedOnce = false;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRepo = _resolveRepository(context);
    if (!identical(nextRepo, _repository)) {
      _bindRepository(nextRepo);
    }
  }

  @override
  void didUpdateWidget(covariant InboxScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _bindRepository(_resolveRepository(context));
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _onlineSub?.cancel();
    super.dispose();
  }

  ChatRepository? _resolveRepository(BuildContext context) {
    if (widget.repository != null) return widget.repository;
    final userId = CurrentUser.idOf(context);
    if (userId == null || userId.isEmpty) return null;
    try {
      return SupabaseChatRepository.forClient(
        Supabase.instance.client,
        userId: userId,
      );
    } catch (_) {
      return null;
    }
  }

  void _bindRepository(ChatRepository? repo) {
    _subscription?.cancel();
    _subscription = null;
    _onlineSub?.cancel();
    _onlineSub = null;
    _repository = repo;
    _conversations = const [];
    _onlineUserIds = const {};
    _errorMessage = null;
    _hasResolvedOnce = false;

    if (repo == null) {
      _isLoading = false;
      return;
    }

    _onlineSub = repo.watchOnlineUserIds().listen(
      (onlineIds) {
        if (!mounted) return;
        setState(() => _onlineUserIds = onlineIds);
      },
      onError: (_) {
        // Bỏ qua lỗi tạm thời từ kênh trạng thái hoạt động.
      },
    );

    _isLoading = true;
    _subscription = repo.watchConversations().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _conversations = items;
          _isLoading = false;
          _hasResolvedOnce = true;
          _errorMessage = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _hasResolvedOnce = true;
          _errorMessage = error is ChatException
              ? error.message
              : 'Không thể tải danh sách hội thoại. Vui lòng thử lại.';
        });
      },
    );
  }

  Future<void> _refresh() async {
    final repo = _repository;
    if (repo == null) return;
    try {
      final items = await repo.getConversations();
      if (!mounted) return;
      setState(() {
        _conversations = items;
        _isLoading = false;
        _hasResolvedOnce = true;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (!_hasResolvedOnce || _conversations.isEmpty) {
        setState(() {
          _isLoading = false;
          _hasResolvedOnce = true;
          _errorMessage = error is ChatException
              ? error.message
              : 'Không thể tải danh sách hội thoại. Vui lòng thử lại.';
        });
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                error is ChatException
                    ? error.message
                    : 'Không thể làm mới danh sách hội thoại.',
              ),
            ),
          );
      }
    }
  }

  Future<void> _openConversation(ChatConversation conversation) async {
    final repo = _repository;
    if (repo == null) return;

    if (widget.onOpenConversation != null) {
      widget.onOpenConversation!(context, conversation);
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          conversation: conversation,
          repository: repo,
          nowProvider: widget.nowProvider,
        ),
      ),
    );
    if (!mounted) return;
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_repository == null) {
      return const EmptyState(
        icon: Icons.chat_bubble_outline,
        title: 'Chưa có cuộc trò chuyện',
        description: 'Khi bạn nhắn tin hỏi mua hoặc có người hỏi về món đồ của bạn, cuộc trò chuyện sẽ hiện ở đây.',
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Tin nhắn',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: chatTextPrimary,
              ),
            ),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading && !_hasResolvedOnce) {
      return const _InboxSkeletonList();
    }

    if (_errorMessage != null && _conversations.isEmpty) {
      return _InboxErrorState(
        message: _errorMessage!,
        onRetry: () {
          setState(() {
            _isLoading = true;
            _errorMessage = null;
          });
          _bindRepository(_repository);
        },
      );
    }

    if (_conversations.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: const EmptyState(
                icon: Icons.chat_bubble_outline,
                title: 'Chưa có cuộc trò chuyện',
                description: 'Khi bạn nhắn tin hỏi mua hoặc có người hỏi về món đồ của bạn, cuộc trò chuyện sẽ hiện ở đây.',
              ),
            ),
          ),
        ),
      );
    }

    final currentUserId = _repository?.currentUserId;
    final now = widget.nowProvider?.call();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _conversations.length,
        separatorBuilder: (_, _) => const Divider(
          height: 1,
          indent: 80,
          endIndent: 16,
          color: chatDivider,
        ),
        itemBuilder: (context, index) {
          final item = _conversations[index];
          return _ConversationTile(
            conversation: item,
            repository: _repository!,
            currentUserId: currentUserId,
            isPartnerOnline: _onlineUserIds.contains(item.partnerId),
            now: now,
            onTap: () => _openConversation(item),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.repository,
    required this.currentUserId,
    required this.isPartnerOnline,
    required this.now,
    required this.onTap,
  });

  final ChatConversation conversation;
  final ChatRepository repository;
  final String? currentUserId;
  final bool isPartnerOnline;
  final DateTime? now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasLastMessage =
        conversation.lastMessageBody != null &&
        conversation.lastMessageBody!.trim().isNotEmpty;
    final previewText = hasLastMessage
        ? (conversation.lastMessageSenderId == currentUserId
              ? 'Bạn: ${conversation.lastMessageBody}'
              : conversation.lastMessageBody!)
        : 'Bắt đầu trao đổi về món đồ này';
    final timeLabel = formatConversationTime(conversation.activityAt, now: now);
    final hasUnread = conversation.hasUnread;
    final unreadLabel = conversation.unreadCount > 99
        ? '99+'
        : conversation.unreadCount.toString();

    return InkWell(
      key: Key('inbox_conversation_${conversation.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ChatAvatar(
              name: conversation.partnerName,
              avatarPath: conversation.partnerAvatarPath,
              repository: repository,
              radius: 26,
              isOnline: isPartnerOnline,
              statusDotKey: Key('inbox_presence_dot_${conversation.id}'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          conversation.partnerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: chatTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: hasUnread
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: hasUnread ? chatTextPrimary : chatTextMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                conversation.listingTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: conversation.isSold
                                      ? chatTextMuted
                                      : chatBrandPrimary,
                                ),
                              ),
                            ),
                            if (conversation.listingSaleStatus !=
                                ChatSaleStatus.active) ...[
                              const SizedBox(width: 6),
                              ChatStatusChip(
                                status: conversation.listingSaleStatus,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (hasUnread) ...[
                        const SizedBox(width: 8),
                        Container(
                          key: Key('inbox_unread_badge_${conversation.id}'),
                          constraints: const BoxConstraints(
                            minWidth: 20,
                            minHeight: 20,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chatUnreadRed,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unreadLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    previewText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: hasLastMessage ? chatTextPrimary : chatTextMuted,
                      fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ChatListingThumbnail(
              coverPath: conversation.listingCoverPath,
              repository: repository,
              size: 56,
              borderRadius: 12,
            ),
          ],
        ),
      ),
    );
  }
}

class _InboxSkeletonList extends StatelessWidget {
  const _InboxSkeletonList();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải danh sách hội thoại',
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (_, _) => Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: Color(0xFFE9F2EF),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 14,
                    width: 120,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2EF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 12,
                    width: 160,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2EF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 12,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2EF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFE9F2EF),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InboxErrorState extends StatelessWidget {
  const _InboxErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: colors.errorContainer,
                child: Icon(
                  Icons.cloud_off_outlined,
                  size: 32,
                  color: colors.onErrorContainer,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Không thể tải tin nhắn',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: chatBrandPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(140, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
