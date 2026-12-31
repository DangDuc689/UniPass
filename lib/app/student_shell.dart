import 'package:material_ui/material_ui.dart';

import '../features/chat/inbox_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/listings/my_listings_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/profile_service.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key, this.onSignOut, this.userId});
  final String? userId;

  final VoidCallback? onSignOut;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> {
  static const _tabStorageKey = PageStorageKey<String>(
    'student_shell_selected_tab',
  );

  int _selectedIndex = 0;
  bool _editing = false;
  bool _restoredTab = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restoredTab) return;
    _restoredTab = true;
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _tabStorageKey);
    if (saved is int && saved >= 0 && saved < 4) {
      _selectedIndex = saved;
    }
  }

  void _select(int index) {
    setState(() => _selectedIndex = index);
    PageStorage.maybeOf(context)
        ?.writeState(context, index, identifier: _tabStorageKey);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: _selectedIndex == 3 ? Colors.white : null,
      appBar: _selectedIndex == 3
          ? null
          : AppBar(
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
            const InboxScreen(),
            if (_selectedIndex == 3)
              ProfileScreen(
                service: widget.userId == null
                    ? null
                    : ProfileService(widget.userId!),
                onTab: _select,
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
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront),
                  label: 'Khám phá',
                ),
                NavigationDestination(
                  icon: Icon(Icons.sell_outlined),
                  selectedIcon: Icon(Icons.sell),
                  label: 'Tin của tôi',
                ),
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  selectedIcon: Icon(Icons.chat_bubble),
                  label: 'Tin nhắn',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Hồ sơ',
                ),
              ],
            ),
    );
  }
}
