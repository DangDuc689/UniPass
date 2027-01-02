import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../categories/data/supabase_category_repository.dart';
import '../../reports/listing_report.dart';
import 'admin_repository.dart';

/// Dùng phiên Supabase của người đang đăng nhập, quyền do database kiểm tra.
class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;
  static const _timeout = Duration(seconds: 12);

  @override
  late final categories = SupabaseCategoryRepository(_client);

  @override
  Future<AdminOverview> getOverview() async {
    final data = await _client
        .rpc<Map<String, dynamic>>('admin_overview')
        .timeout(_timeout);
    final listings = data['listings'] as Map;
    final reports = data['reports'] as Map;
    final students = data['students'] as Map;
    return AdminOverview(
      since: DateTime.parse(data['since'] as String),
      counts: {
        AdminMetric.listings: listings['total'] as int,
        AdminMetric.visible: listings['visible'] as int,
        AdminMetric.hidden: listings['hidden'] as int,
        AdminMetric.recentListings: listings['recent'] as int,
        AdminMetric.free: listings['free'] as int,
        AdminMetric.pending: reports['pending'] as int,
        AdminMetric.resolved: reports['resolved'] as int,
        AdminMetric.students: students['total'] as int,
        AdminMetric.locked: students['locked'] as int,
        AdminMetric.recentStudents: students['recent'] as int,
      },
      latestReports: [
        for (final row in data['latest_reports'] as List)
          (
            listingId: row['listing_id'] as String,
            title: row['title'] as String,
            reason: ReportReason.fromCode(row['reason'] as String),
          ),
      ],
      latestListings: [
        for (final row in data['latest_listings'] as List)
          _listing(row as Map<String, dynamic>),
      ],
    );
  }

  @override
  Future<List<AdminListing>> getListings() async {
    final rows = await _client
        .rpc<List<Map<String, dynamic>>>('admin_listing_rows')
        .timeout(_timeout);
    return rows.map(_listing).toList();
  }

  AdminListing _listing(Map<String, dynamic> row) => AdminListing(
    id: row['id'] as String,
    title: row['title'] as String,
    ownerName: row['owner_name'] as String,
    saleStatus: row['sale_status'] as String,
    isHidden: row['is_hidden_by_admin'] as bool,
    isRecent: row['is_recent'] as bool? ?? false,
    isFree: row['is_free'] as bool? ?? false,
    coverPath: row['cover_path'] as String?,
  );

  @override
  Future<List<ReportGroup>> getReports(
    ReportStatus status, {
    DateTime? since,
    String? listingId,
  }) async {
    final rows = await _client
        .rpc<List<Map<String, dynamic>>>(
          'admin_report_groups',
          params: {
            'report_status': status.name,
            if (since != null) 'since_time': since.toUtc().toIso8601String(),
            'target_id': ?listingId,
          },
        )
        .timeout(_timeout);
    return [
      for (final row in rows)
        ReportGroup(_listing(row), [
          for (final item in row['reports'] as List)
            (
              reason: ReportReason.fromCode(item['reason'] as String),
              note: item['note'] as String?,
            ),
        ]),
    ];
  }

  @override
  Future<void> processReports(String listingId, {required bool hide}) async {
    await _client
        .rpc(
          'admin_process_reports',
          params: {'target_id': listingId, 'hide_listing': hide},
        )
        .timeout(_timeout);
  }

  @override
  Future<List<AdminAccount>> getAccounts() async {
    final rows = await _client
        .rpc<List<Map<String, dynamic>>>('admin_student_rows')
        .timeout(_timeout);
    return [
      for (final row in rows)
        AdminAccount(
          id: row['id'] as String,
          displayName: row['display_name'] as String,
          email: row['email'] as String? ?? '',
          isLocked: row['is_locked'] as bool,
          isRecent: row['is_recent'] as bool,
          avatarPath: row['avatar_url'] as String?,
        ),
    ];
  }

  @override
  Future<void> setHidden(String listingId, bool hidden) async {
    await _client
        .rpc(
          'admin_set_hidden',
          params: {'target_id': listingId, 'hidden': hidden},
        )
        .timeout(_timeout);
  }

  @override
  Future<void> setLocked(String userId, bool locked) async {
    await _client
        .rpc(
          'admin_set_locked',
          params: {'target_id': userId, 'locked': locked},
        )
        .timeout(_timeout);
  }

  @override
  Future<Uint8List> downloadPhoto(AdminEntry entry) {
    final bucket = entry is AdminListing
        ? 'unipass-listings'
        : 'unipass-avatars';
    return _client.storage
        .from(bucket)
        .download(entry.photoPath!)
        .timeout(_timeout);
  }
}
