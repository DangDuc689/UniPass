// Chạy độc lập bằng flutter run -t tool/admin_demo.dart, không cần tài khoản.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/admin/data/admin_repository.dart';
import 'package:unipass/features/categories/data/category_repository.dart';
import 'package:unipass/features/reports/listing_report.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    home: AdminScreen(
      repository: DemoAdminRepository(),
      onSignOut: SystemNavigator.pop,
    ),
  ),
);

class DemoAdminRepository implements AdminRepository {
  @override
  final categories = InMemoryCategoryRepository();

  final _reports =
      <
        ({
          String listingId,
          ReportDetail detail,
          ReportStatus status,
          DateTime time,
        })
      >[];

  DemoAdminRepository() {
    addReport('headphones', ReportReason.wrongCategory);
    addReport('ticket', ReportReason.spam);
    addReport('ticket', ReportReason.fraud, 'Yêu cầu chuyển khoản trước.');
  }

  void addReport(String listingId, ReportReason reason, [String? note]) {
    _reports.insert(0, (
      listingId: listingId,
      detail: (reason: reason, note: note),
      status: ReportStatus.pending,
      time: DateTime.now(),
    ));
  }

  @override
  Future<List<ReportGroup>> getReports(
    ReportStatus status, {
    DateTime? since,
    String? listingId,
  }) async {
    final groups = <String, List<ReportDetail>>{};
    for (final report in _reports) {
      if (report.status != status ||
          (since != null && report.time.isBefore(since)) ||
          (listingId != null && report.listingId != listingId)) {
        continue;
      }
      (groups[report.listingId] ??= []).add(report.detail);
    }
    return [
      for (final group in groups.entries)
        ReportGroup(
          _listings.firstWhere((item) => item.id == group.key),
          group.value,
        ),
    ];
  }

  @override
  Future<void> processReports(String listingId, {required bool hide}) async {
    if ((await getReports(
      ReportStatus.pending,
      listingId: listingId,
    )).isEmpty) {
      throw StateError('Không có báo cáo chờ xử lý.');
    }
    if (hide) await setHidden(listingId, true);
    for (var i = 0; i < _reports.length; i++) {
      final report = _reports[i];
      if (report.listingId == listingId &&
          report.status == ReportStatus.pending) {
        _reports[i] = (
          listingId: listingId,
          detail: report.detail,
          status: hide ? ReportStatus.resolved : ReportStatus.dismissed,
          time: DateTime.now(),
        );
      }
    }
  }

  final _listings = <AdminListing>[
    const AdminListing(
      id: 'ticket',
      isRecent: true,
      title: 'Vé sự kiện',
      ownerName: 'Tuấn Kiệt',
      saleStatus: 'active',
      isHidden: false,
    ),
    const AdminListing(
      id: 'book',
      isRecent: true,
      coverPath: 'assets/explore/calculus.jpg',
      title: 'Giáo trình Giải tích 1',
      ownerName: 'Minh Anh',
      saleStatus: 'sold',
      isHidden: false,
    ),
    const AdminListing(
      id: 'lamp',
      isRecent: true,
      isFree: true,
      coverPath: 'assets/explore/desk_lamp.jpg',
      title: 'Đèn bàn học',
      ownerName: 'Hoàng Nam',
      saleStatus: 'reserved',
      isHidden: false,
    ),
    const AdminListing(
      id: 'bag',
      coverPath: 'assets/explore/backpack.jpg',
      title: 'Balo vải canvas',
      ownerName: 'Thu Hà',
      saleStatus: 'active',
      isHidden: true,
    ),
    const AdminListing(
      id: 'headphones',
      coverPath: 'assets/explore/headphones.jpg',
      title: 'Tai nghe Sony',
      ownerName: 'Gia Huy',
      saleStatus: 'active',
      isHidden: false,
    ),
  ];
  final _accounts = <AdminAccount>[
    const AdminAccount(
      id: 'ma',
      isRecent: true,
      displayName: 'Minh Anh',
      email: 'minhanh@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'hn',
      isRecent: true,
      displayName: 'Hoàng Nam',
      email: 'hoangnam@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'tk',
      displayName: 'Tuấn Kiệt',
      email: 'tuankiet@example.com',
      isLocked: true,
    ),
    const AdminAccount(
      id: 'th',
      displayName: 'Thu Hà',
      email: 'thuha@example.com',
      isLocked: false,
    ),
    const AdminAccount(
      id: 'gh',
      displayName: 'Gia Huy',
      email: 'giahuy@example.com',
      isLocked: false,
    ),
  ];

  @override
  Future<AdminOverview> getOverview() async {
    final since = DateTime.now().subtract(const Duration(days: 7));
    final pending = _reports.where((r) => r.status == ReportStatus.pending);
    final hidden = _listings.where((l) => l.isHidden).length;
    return AdminOverview(
      since: since,
      counts: {
        AdminMetric.listings: _listings.length,
        AdminMetric.visible: _listings.length - hidden,
        AdminMetric.hidden: hidden,
        AdminMetric.recentListings: _listings.where((l) => l.isRecent).length,
        AdminMetric.free: _listings.where((l) => l.isFree).length,
        AdminMetric.pending: pending.length,
        AdminMetric.resolved: _reports
            .where(
              (r) =>
                  r.status == ReportStatus.resolved && !r.time.isBefore(since),
            )
            .length,
        AdminMetric.students: _accounts.length,
        AdminMetric.locked: _accounts.where((a) => a.isLocked).length,
        AdminMetric.recentStudents: _accounts.where((a) => a.isRecent).length,
      },
      latestReports: [
        for (final report in pending.take(5))
          (
            listingId: report.listingId,
            title: _listings.firstWhere((l) => l.id == report.listingId).name,
            reason: report.detail.reason,
          ),
      ],
      latestListings: _listings.take(5).toList(),
    );
  }

  @override
  Future<List<AdminListing>> getListings() async =>
      List.unmodifiable(_listings);
  @override
  Future<List<AdminAccount>> getAccounts() async =>
      List.unmodifiable(_accounts);
  @override
  Future<void> setHidden(String listingId, bool hidden) async {
    final index = _listings.indexWhere((item) => item.id == listingId);
    final row = _listings[index];
    _listings[index] = AdminListing(
      id: row.id,
      title: row.name,
      ownerName: row.ownerName,
      saleStatus: row.saleStatus,
      isHidden: hidden,
      isRecent: row.isRecent,
      isFree: row.isFree,
      coverPath: row.photoPath,
    );
  }

  @override
  Future<void> setLocked(String userId, bool locked) async {
    final index = _accounts.indexWhere((item) => item.id == userId);
    final row = _accounts[index];
    _accounts[index] = AdminAccount(
      id: row.id,
      displayName: row.name,
      email: row.email,
      isLocked: locked,
      isRecent: row.isRecent,
    );
  }

  @override
  Future<Uint8List> downloadPhoto(AdminEntry entry) async =>
      (await rootBundle.load(entry.photoPath!)).buffer.asUint8List();
}
