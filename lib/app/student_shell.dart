import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/chat/data/chat_repository.dart';
import '../features/chat/data/supabase_chat_repository.dart';
import '../features/chat/inbox_screen.dart';
import '../features/chat/models/chat_models.dart';
import '../features/explore/data/listing_explore_repository.dart';
import '../features/explore/explore_screen.dart';
import '../features/listings/data/supabase_listing_repository.dart';
import '../features/listings/my_listings_screen.dart';
import '../features/notifications/notification_bell.dart';
import '../features/notifications/notification_controller.dart';
import '../features/notifications/notification_screen.dart';
import '../features/notifications/notification_service.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/profile_service.dart';
import '../features/profile/saved_controller.dart';
import '../features/profile/saved_service.dart';
import 'auth_gate.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({
    super.key,
    this.onSignOut,
    this.userId,
    this.chatRepository,
  });

  final String? userId;
  final VoidCallback? onSignOut;
  final ChatRepository? chatRepository;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver {
  static const _tabStorageKey = PageStorageKey<String>(
    'student_shell_selected_tab',
  );

  int _selectedIndex = 0;
  SavedController? _saved;
  NotificationController? _notifications;
  int _myListingsRefreshTick = 0;
  bool _editing = false;
  bool _restoredTab = false;
  int _unreadCount = 0;
  ChatRepository? _chatRepository;
  StreamSubscription<List<ChatConversation>>? _unreadSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bindSaved();
    _bindNotifications();
  }

  void _bindSaved() {
    _saved?.dispose();
    final id = widget.userId;
    _saved = id == null ? null : SavedController(SavedService(id));
    unawaited(_saved?.refresh());
  }

  void _bindNotifications() {
    _notifications?.dispose();
    final id = widget.userId;
    _notifications = id == null || id.isEmpty
        ? null
        : (NotificationController(NotificationService(id))..start());
  }

  Future<void> _openNotifications() async {
    final controller = _notifications;
    if (controller == null) return;
    final client = Supabase.instance.client;
    final repository = ListingExploreRepository(
      SupabaseListingRepository.forClient(
        client,
        ownerId: controller.service.userId,
      ),
      client: client,
    );
    unawaited(controller.refresh());
    await controller.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NotificationScreen(
          controller: controller,
          saved: _saved,
          repository: repository,
          onMyListings: () {
            if (mounted && identical(controller, _notifications)) _select(1);
          },
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restoredTab) {
      _restoredTab = true;
      final saved = PageStorage.maybeOf(context)
          ?.readState(context, identifier: _tabStorageKey);
      if (saved is int && saved >= 0 && saved < 4) {
        _selectedIndex = saved;
      }
    }
    final nextRepo = _resolveChatRepository(context);
    if (!identical(nextRepo, _chatRepository)) {
      _bindUnreadWatcher(nextRepo);
    }
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _bindSaved();
      _bindNotifications();
    }
    if (!identical(oldWidget.chatRepository, widget.chatRepository)) {
      _bindUnreadWatcher(_resolveChatRepository(context));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_saved?.refresh());
      unawaited(_notifications?.refresh());
      if (_selectedIndex == 1 && mounted) {
        setState(() => _myListingsRefreshTick++);
      }
    }
    final repo = _chatRepository;
    if (repo == null) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(repo.setPresenceOnline(true));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(repo.setPresenceOnline(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saved?.dispose();
    _notifications?.dispose();
    _unreadSub?.cancel();
    final repo = _chatRepository;
    if (repo != null) {
      unawaited(repo.setPresenceOnline(false));
    }
    super.dispose();
  }

  ChatRepository? _resolveChatRepository(BuildContext context) {
    if (widget.chatRepository != null) return widget.chatRepository;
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

  void _bindUnreadWatcher(ChatRepository? repo) {
    final previousRepo = _chatRepository;
    if (previousRepo != null && !identical(previousRepo, repo)) {
      unawaited(previousRepo.setPresenceOnline(false));
    }
    _unreadSub?.cancel();
    _unreadSub = null;
    _chatRepository = repo;
    _unreadCount = 0;

    if (repo == null) return;
    unawaited(repo.setPresenceOnline(true));
    _unreadSub = repo.watchConversations().listen(
      (items) {
        if (!mounted) return;
        final total = items.fold<int>(0, (sum, item) => sum + item.unreadCount);
        if (total != _unreadCount) {
          setState(() => _unreadCount = total);
        }
      },
      onError: (_) {
        // Giữ nguyên số badge hiện có nếu mạng chập chờn tạm thời.
      },
    );
  }

  Widget _buildChatNavIcon(IconData iconData) {
    return Badge.count(
      count: _unreadCount,
      maxCount: 99,
      isLabelVisible: _unreadCount > 0,
      backgroundColor: const Color(0xFFD93025),
      textColor: Colors.white,
      child: Icon(iconData),
    );
  }

  void _select(int index) {
    setState(() {
      _selectedIndex = index;
      if (index == 1) {
        _myListingsRefreshTick++;
      }
    });
    PageStorage.maybeOf(context)
        ?.writeState(context, index, identifier: _tabStorageKey);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bell = _notifications == null
        ? null
        : NotificationBell(
            controller: _notifications!,
            onPressed: _openNotifications,
          );
    return Scaffold(
      backgroundColor: _selectedIndex == 3 ? Colors.white : null,
      appBar: _selectedIndex == 3
          ? null
          : AppBar(
              actions: [
                ?bell,
                if (widget.onSignOut != null)
                  IconButton(
                    tooltip: 'Đăng xuất',
                    icon: const Icon(Icons.logout),
                    onPressed: widget.onSignOut,
                  ),
              ],
              centerTitle: false,
              title: Text(
                'UniPass',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            ExploreScreen(saved: _saved),
            MyListingsScreen(refreshTrigger: _myListingsRefreshTick),
            InboxScreen(repository: widget.chatRepository),
            if (_selectedIndex == 3)
              ProfileScreen(
                key: ValueKey(widget.userId),
                saved: _saved,
                notificationBell: bell,
                service: widget.userId == null
                    ? null
                    : ProfileService(widget.userId!),
                onSignOut: widget.onSignOut,
                onEditing: (value) => setState(() => _editing = value),
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: _editing
          ? null
          : NavigationBar(
              backgroundColor: _selectedIndex == 3 ? Colors.white : null,
              indicatorColor: _selectedIndex == 3
                  ? const Color(0xff9ef3da)
                  : null,
              selectedIndex: _selectedIndex,
              onDestinationSelected: _select,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront),
                  label: 'Khám phá',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.sell_outlined),
                  selectedIcon: Icon(Icons.sell),
                  label: 'Tin của tôi',
                ),
                NavigationDestination(
                  icon: _buildChatNavIcon(Icons.chat_bubble_outline),
                  selectedIcon: _buildChatNavIcon(Icons.chat_bubble),
                  label: 'Tin nhắn',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Hồ sơ',
                ),
              ],
            ),
    );
  }
}
