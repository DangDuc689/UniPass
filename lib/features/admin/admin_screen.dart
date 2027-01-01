import 'package:material_ui/material_ui.dart';

import '../categories/category_admin_tab.dart';
import '../categories/widgets/category_theme.dart';
import 'data/admin_repository.dart';
import 'widgets/moderation_tab.dart';
import 'widgets/reports_tab.dart';

/// Không giữ hộp thoại hoặc biểu mẫu quản trị trên màn hình sau khi mất quyền.
class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    required this.repository,
    required this.onSignOut,
  });
  final AdminRepository repository;
  final VoidCallback onSignOut;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => Theme(
    data: categoryTheme(),
    child: NavigatorPopHandler<Object?>(
      onPopWithResult: (value) => _navigator.currentState?.pop(value),
      child: Navigator(
        key: _navigator,
        pages: [
          MaterialPage<void>(
            child: _Workspace(
              repository: widget.repository,
              onSignOut: widget.onSignOut,
            ),
          ),
        ],
        onDidRemovePage: (_) {},
      ),
    ),
  );
}

class _Workspace extends StatefulWidget {
  const _Workspace({required this.repository, required this.onSignOut});
  final AdminRepository repository;
  final VoidCallback onSignOut;

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  int _listingRevision = 0;
  AdminRepository get repository => widget.repository;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: [
                  Image.asset('assets/auth/logo.png', width: 36, height: 36),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'UniPass',
                            style: TextStyle(
                              fontSize: 22,
                              color: evergreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: mint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Quản trị',
                              style: TextStyle(
                                color: evergreen,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đăng xuất',
                    onPressed: widget.onSignOut,
                    icon: const Icon(Icons.logout_rounded, color: muted),
                  ),
                ],
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: evergreen,
              indicatorColor: evergreen,
              dividerColor: Color(0xffe4ece9),
              unselectedLabelColor: muted,
              labelPadding: EdgeInsets.symmetric(horizontal: 12),
              labelStyle: TextStyle(
                fontFamily: 'BeVietnamPro',
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
              tabs: [
                Tab(text: 'Tin đăng'),
                Tab(text: 'Báo cáo'),
                Tab(text: 'Tài khoản'),
                Tab(text: 'Danh mục'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ModerationTab(
                    key: ValueKey(_listingRevision),
                    repository: repository,
                    accounts: false,
                  ),
                  ReportsTab(
                    repository: repository,
                    onHidden: () => setState(() => _listingRevision++),
                  ),
                  ModerationTab(repository: repository, accounts: true),
                  CategoryAdminTab(repository: repository.categories),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
