import 'dart:typed_data';

import '../../categories/data/category_repository.dart';
import '../../reports/listing_report.dart';

sealed class AdminEntry {
  const AdminEntry(this.id, this.name, this.photoPath, this.isRecent);

  final String id;
  final String name;
  final String? photoPath;
  final bool isRecent;
}

final class AdminListing extends AdminEntry {
  const AdminListing({
    required String id,
    required String title,
    required this.ownerName,
    required this.saleStatus,
    required this.isHidden,
    bool isRecent = false,
    this.isFree = false,
    String? coverPath,
  }) : super(id, title, coverPath, isRecent);

  final String ownerName;
  final String saleStatus;
  final bool isHidden;
  final bool isFree;

  String get saleLabel => switch (saleStatus) {
    'active' => 'Đang bán',
    'reserved' => 'Đã giữ chỗ',
    'sold' => 'Đã bán',
    'removed' => 'Đã gỡ',
    _ => 'Chưa rõ trạng thái',
  };
}

final class AdminAccount extends AdminEntry {
  const AdminAccount({
    required String id,
    required String displayName,
    required this.email,
    required this.isLocked,
    bool isRecent = false,
    String? avatarPath,
  }) : super(id, displayName, avatarPath, isRecent);

  final String email;
  final bool isLocked;
}

enum ReportStatus {
  pending('Chờ xử lý'),
  resolved('Đã xử lý'),
  dismissed('Bỏ qua');

  const ReportStatus(this.label);
  final String label;
}

typedef ReportDetail = ({ReportReason reason, String? note});

class ReportGroup {
  const ReportGroup(this.listing, this.reports);
  final AdminListing listing;
  final List<ReportDetail> reports;
}

enum AdminMetric {
  listings('Tổng tin'),
  visible('Đang hiện'),
  hidden('Đã ẩn'),
  recentListings('Tin mới · 7 ngày'),
  free('Cho tặng'),
  pending('Chờ xử lý'),
  resolved('Đã xử lý · 7 ngày'),
  students('Tổng sinh viên'),
  locked('Bị khóa'),
  recentStudents('Mới · 7 ngày');

  const AdminMetric(this.label);
  final String label;
}

typedef ReportPreview = ({String listingId, String title, ReportReason reason});

class AdminOverview {
  const AdminOverview({
    required this.since,
    required this.counts,
    required this.latestReports,
    required this.latestListings,
  });

  final DateTime since;
  final Map<AdminMetric, int> counts;
  final List<ReportPreview> latestReports;
  final List<AdminListing> latestListings;
}

abstract interface class AdminRepository {
  CategoryRepository get categories;
  Future<AdminOverview> getOverview();
  Future<List<AdminListing>> getListings();
  Future<List<AdminAccount>> getAccounts();
  Future<List<ReportGroup>> getReports(
    ReportStatus status, {
    DateTime? since,
    String? listingId,
  });
  Future<void> processReports(String listingId, {required bool hide});
  Future<void> setHidden(String listingId, bool hidden);
  Future<void> setLocked(String userId, bool locked);
  Future<Uint8List> downloadPhoto(AdminEntry entry);
}
