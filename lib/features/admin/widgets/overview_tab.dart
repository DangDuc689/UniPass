import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';
import '../data/admin_repository.dart';
import 'entry_photo.dart';

typedef OpenMetric = void Function(
  AdminMetric metric, {
  String? listingId,
  DateTime? since,
});

class OverviewTab extends StatefulWidget {
  const OverviewTab({
    super.key,
    required this.repository,
    required this.onOpen,
  });
  final AdminRepository repository;
  final OpenMetric onOpen;

  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  late Future<AdminOverview> _overview = widget.repository.getOverview();

  @override
  void didUpdateWidget(OverviewTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _overview = widget.repository.getOverview();
    }
  }

  Future<void> _refresh() async {
    final next = widget.repository.getOverview();
    setState(() {
      _overview = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder hiển thị lỗi và nút thử lại.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminOverview>(
    future: _overview,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 36, color: muted),
              const SizedBox(height: 12),
              const Text('Không tải được tổng quan.'),
              TextButton(onPressed: _refresh, child: const Text('Thử lại')),
            ],
          ),
        );
      }
      final data = snapshot.requireData;
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          key: const PageStorageKey('admin-overview'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _heading(Icons.sell_outlined, 'Bài đăng'),
            _metrics(data, [
              AdminMetric.listings,
              AdminMetric.visible,
              AdminMetric.hidden,
            ]),
            const SizedBox(height: 8),
            _metrics(data, [AdminMetric.recentListings, AdminMetric.free]),
            _heading(Icons.flag_outlined, 'Báo cáo'),
            _metrics(data, [AdminMetric.pending, AdminMetric.resolved]),
            _heading(Icons.people_outline_rounded, 'Người dùng'),
            _metrics(data, [
              AdminMetric.students,
              AdminMetric.locked,
              AdminMetric.recentStudents,
            ]),
            _heading(Icons.schedule_rounded, 'Báo cáo chờ xử lý mới nhất'),
            if (data.latestReports.isEmpty)
              _empty('Không có báo cáo chờ xử lý.'),
            for (final (i, report) in data.latestReports.indexed)
              _row(
                key: 'latest-report-$i',
                title: report.title,
                subtitle: report.reason.label,
                leading: const CircleAvatar(
                  backgroundColor: mint,
                  foregroundColor: evergreen,
                  child: Icon(Icons.flag_outlined, size: 21),
                ),
                onTap: () => widget.onOpen(
                  AdminMetric.pending,
                  listingId: report.listingId,
                ),
              ),
            _heading(Icons.article_outlined, 'Tin mới đăng'),
            if (data.latestListings.isEmpty) _empty('Chưa có tin đăng.'),
            for (final listing in data.latestListings)
              _row(
                key: 'latest-listing-${listing.id}',
                title: listing.name,
                subtitle:
                    '${listing.ownerName} · ${listing.isHidden ? 'Đã ẩn' : 'Đang hiện'}',
                leading: EntryPhoto(
                  entry: listing,
                  repository: widget.repository,
                ),
                onTap: () =>
                    widget.onOpen(AdminMetric.listings, listingId: listing.id),
              ),
          ],
        ),
      );
    },
  );

  Widget _heading(IconData icon, String label) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Row(
      children: [
        Icon(icon, color: evergreen, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  Widget _metrics(AdminOverview data, List<AdminMetric> metrics) =>
      LayoutBuilder(
        builder: (context, bounds) {
          final stack =
              bounds.maxWidth / metrics.length <
              MediaQuery.textScalerOf(context).scale(91);
          final tiles = [for (final metric in metrics) _tile(data, metric)];
          if (stack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: tiles,
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [for (final tile in tiles) Expanded(child: tile)],
            ),
          );
        },
      );

  Widget _tile(AdminOverview data, AdminMetric metric) => Material(
    color: metric == AdminMetric.pending ? mint : fieldColor,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('metric-${metric.name}'),
      onTap: () => widget.onOpen(
        metric,
        since: metric == AdminMetric.resolved ? data.since : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${data.counts[metric]!}',
                      style: const TextStyle(
                        fontSize: 23,
                        color: evergreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, size: 18, color: muted),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              metric.label,
              style: const TextStyle(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _empty(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(message, style: const TextStyle(color: muted)),
  );

  Widget _row({
    required String key,
    required Widget leading,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => Column(
    children: [
      ListTile(
        key: ValueKey(key),
        contentPadding: EdgeInsets.zero,
        leading: leading,
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, color: muted),
        onTap: onTap,
      ),
      const Divider(height: 1, color: Color(0xffe4ece9)),
    ],
  );
}
