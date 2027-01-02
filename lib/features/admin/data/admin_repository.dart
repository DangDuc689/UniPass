import 'dart:typed_data';

import '../../categories/data/category_repository.dart';
import '../../reports/listing_report.dart';

sealed class AdminEntry {
  const AdminEntry(this.id, this.name, this.photoPath);

  final String id;
  final String name;
  final String? photoPath;
}

final class AdminListing extends AdminEntry {
  const AdminListing({
    required String id,
    required String title,
    required this.ownerName,
    required this.saleStatus,
    required this.isHidden,
    String? coverPath,
  }) : super(id, title, coverPath);

  final String ownerName;
  final String saleStatus;
  final bool isHidden;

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
    String? avatarPath,
  }) : super(id, displayName, avatarPath);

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

abstract interface class AdminRepository {
  CategoryRepository get categories;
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
