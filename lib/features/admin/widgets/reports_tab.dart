import 'package:material_ui/material_ui.dart';

import '../../categories/widgets/category_theme.dart';
import '../data/admin_repository.dart';
import 'entry_photo.dart';
import 'status_filters.dart';

class ReportsTab extends StatefulWidget {
  const ReportsTab({
    super.key,
    required this.repository,
    required this.onHidden,
    this.since,
    this.listingId,
  });
  final AdminRepository repository;
  final VoidCallback onHidden;
  final DateTime? since;
  final String? listingId;

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  late DateTime? _since = widget.since;
  late String? _listingId = widget.listingId;
  late ReportStatus _status = _since == null
      ? ReportStatus.pending
      : ReportStatus.resolved;
  bool _saving = false;
  late Future<List<ReportGroup>> _groups = _fetch();
  Future<List<ReportGroup>> _fetch() => widget.repository.getReports(
    _status,
    since: _since,
    listingId: _listingId,
  );

  void _select(ReportStatus status) {
    _status = status;
    _since = null;
    _listingId = null;
    _reload();
  }

  Future<void> _reload() async {
    final future = _fetch();
    setState(() {
      _groups = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder hiển thị lỗi và cho phép thử lại.
    }
  }

  Future<void> _process(ReportGroup group, {required bool hide}) async {
    if (_saving) return;
    final listing = group.listing;
    final color = hide ? Theme.of(context).colorScheme.error : evergreen;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        icon: Icon(
          hide ? Icons.visibility_off_outlined : Icons.done_all_rounded,
          color: color,
        ),
        title: Text(
          hide ? 'Ẩn tin đăng?' : 'Bỏ qua báo cáo?',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _identity(group),
            const SizedBox(height: 16),
            Text(
              hide
                  ? 'Tin sẽ bị ẩn khỏi Khám phá và giữ nguyên trạng thái bán. Tất cả báo cáo đang chờ của tin sẽ chuyển sang Đã xử lý.'
                  : 'Tất cả báo cáo đang chờ của tin sẽ chuyển sang Bỏ qua. Tin giữ nguyên trạng thái hiển thị.',
              style: const TextStyle(fontSize: 14, height: 1.5, color: muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.pop(context, true),
            child: Text(hide ? 'Ẩn tin' : 'Bỏ qua'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await widget.repository.processReports(listing.id, hide: hide);
      if (!mounted) return;
      if (hide) widget.onHidden();
      await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Không thể xử lý báo cáo. Hãy làm mới danh sách và thử lại.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _identity(ReportGroup group) {
    final listing = group.listing;
    return Row(
      children: [
        EntryPhoto(entry: listing, repository: widget.repository),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                listing.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
              Text(
                [
                  listing.ownerName,
                  listing.saleLabel,
                  if (listing.isHidden) 'Đã ẩn',
                ].join(' · '),
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              Text(
                '${group.reports.length} lượt báo cáo',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: evergreen,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(ReportGroup group) {
    final listing = group.listing;
    final reasons = <String, int>{};
    for (final report in group.reports) {
      reasons.update(report.reason.label, (n) => n + 1, ifAbsent: () => 1);
    }
    return Padding(
      key: ValueKey('reports-${listing.id}'),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _identity(group),
          const SizedBox(height: 10),
          Text(
            [
              for (final e in reasons.entries)
                e.value == 1 ? e.key : '${e.key} (×${e.value})',
            ].join(' · '),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          for (final report in group.reports)
            if (report.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${report.reason.label} — ${report.note}',
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
              ),
          if (_status == ReportStatus.pending)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: ValueKey('dismiss-${listing.id}'),
                    onPressed: _saving
                        ? null
                        : () => _process(group, hide: false),
                    child: const Text('Bỏ qua'),
                  ),
                  if (listing.saleStatus != 'removed')
                    OutlinedButton.icon(
                      key: ValueKey('hide-${listing.id}'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                        side: const BorderSide(color: Color(0xffc8d7d2)),
                      ),
                      onPressed: _saving
                          ? null
                          : () => _process(group, hide: true),
                      icon: const Icon(Icons.visibility_off_outlined, size: 17),
                      label: Text(listing.isHidden ? 'Giữ ẩn' : 'Ẩn tin'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      StatusFilters(
        options: {for (final s in ReportStatus.values) s: s.label},
        selected: _status,
        onSelected: _select,
      ),
      if (_since != null || _listingId != null)
        InputChip(
          label: Text(_since != null ? '7 ngày qua' : 'Tin đã chọn'),
          onDeleted: () => _select(_status),
        ),
      if (_saving) const LinearProgressIndicator(minHeight: 2),
      Expanded(
        child: FutureBuilder<List<ReportGroup>>(
          future: _groups,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Không tải được báo cáo.'),
                    TextButton(
                      onPressed: _reload,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              );
            }
            final groups = snapshot.requireData;
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: groups.isEmpty ? 1 : groups.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: Color(0xffe4ece9)),
                itemBuilder: (context, i) => groups.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 56),
                        child: Center(
                          child: Text('Không có báo cáo trong mục này.'),
                        ),
                      )
                    : _row(groups[i]),
              ),
            );
          },
        ),
      ),
    ],
  );
}
