import 'package:material_ui/material_ui.dart';

import '../categories/category_admin_tab.dart';
import '../categories/widgets/category_theme.dart';
import 'data/admin_repository.dart';
import 'widgets/moderation_tab.dart';
import 'widgets/overview_tab.dart';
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

class _WorkspaceState extends State<_Workspace>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 5, vsync: this)
    ..addListener(_resetOnReturn);
  EntryFilter _listingFilter = EntryFilter.all;
  EntryFilter _accountFilter = EntryFilter.all;
  DateTime? _since;
  String? _listingId;
  String? _reportListingId;
  int _listingRevision = 0;
  AdminRepository get repository => widget.repository;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _resetOnReturn() {
    if (_tabs.index != 0 || _tabs.indexIsChanging) return;
    setState(() {
      _listingFilter = _accountFilter = EntryFilter.all;
      _since = null;
      _listingId = _reportListingId = null;
    });
  }

  void _open(AdminMetric metric, {String? listingId, DateTime? since}) {
    final filter = switch (metric) {
      AdminMetric.visible => EntryFilter.normal,
      AdminMetric.hidden || AdminMetric.locked => EntryFilter.flagged,
      AdminMetric.recentListings ||
      AdminMetric.recentStudents => EntryFilter.recent,
      AdminMetric.free => EntryFilter.free,
      _ => EntryFilter.all,
    };
    final tab = switch (metric) {
      AdminMetric.pending || AdminMetric.resolved => 2,
      AdminMetric.students ||
      AdminMetric.locked ||
      AdminMetric.recentStudents => 3,
      _ => 1,
    };
    setState(() {
      switch (tab) {
        case 1:
          _listingFilter = filter;
          _listingId = listingId;
        case 2:
          _since = since;
          _reportListingId = listingId;
        case 3:
          _accountFilter = filter;
      }
    });
    // Cập nhật bộ lọc trước khi TabBarView bắt đầu chuyển qua nhiều trang.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tabs.animateTo(tab);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: evergreen,
            indicatorColor: evergreen,
            dividerColor: const Color(0xffe4ece9),
            unselectedLabelColor: muted,
            labelPadding: const EdgeInsets.symmetric(horizontal: 7),
            labelStyle: const TextStyle(
              fontFamily: 'BeVietnamPro',
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: const [
              Tab(text: 'Tổng quan'),
              Tab(text: 'Tin đăng'),
              Tab(text: 'Báo cáo'),
              Tab(text: 'Tài khoản'),
              Tab(text: 'Danh mục'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                OverviewTab(repository: repository, onOpen: _open),
                ModerationTab(
                  key: ValueKey((_listingRevision, _listingFilter, _listingId)),
                  initialFilter: _listingFilter,
                  listingId: _listingId,
                  repository: repository,
                  accounts: false,
                ),
                ReportsTab(
                  key: ValueKey((_since, _reportListingId)),
                  since: _since,
                  listingId: _reportListingId,
                  repository: repository,
                  onHidden: () => setState(() => _listingRevision++),
                ),
                ModerationTab(
                  key: ValueKey(_accountFilter),
                  initialFilter: _accountFilter,
                  repository: repository,
                  accounts: true,
                ),
                CategoryAdminTab(repository: repository.categories),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
