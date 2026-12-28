import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/chat/data/chat_repository.dart';
import '../features/chat/data/supabase_chat_repository.dart';
import '../features/chat/inbox_screen.dart';
import '../features/chat/models/chat_models.dart';
import '../features/explore/explore_screen.dart';
import '../features/listings/my_listings_screen.dart';
import '../features/profile/profile_screen.dart';
import 'auth_gate.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key, this.onSignOut, this.chatRepository});

  final VoidCallback? onSignOut;
  final ChatRepository? chatRepository;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  int _unreadCount = 0;
  ChatRepository? _chatRepository;
  StreamSubscription<List<ChatConversation>>? _unreadSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRepo = _resolveChatRepository(context);
    if (!identical(nextRepo, _chatRepository)) {
      _bindUnreadWatcher(nextRepo);
    }
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.chatRepository, widget.chatRepository)) {
      _bindUnreadWatcher(_resolveChatRepository(context));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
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
            const ExploreScreen(),
            const MyListingsScreen(),
            InboxScreen(repository: widget.chatRepository),
            const ProfileScreen(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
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
