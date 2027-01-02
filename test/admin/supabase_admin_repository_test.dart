import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/admin/data/admin_repository.dart';
import 'package:unipass/features/admin/data/supabase_admin_repository.dart';
import 'package:unipass/features/categories/models/category.dart';
import 'package:unipass/features/reports/listing_report.dart';

void main() {
  test('SDK Supabase gửi đúng tham số RPC và mã danh mục cố định', () async {
    // Mô phỏng các phản hồi PostgREST. Phần RLS được kiểm tra riêng bằng SQL.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final calls = <String, dynamic>{};
    server.listen((request) async {
      final path = request.uri.pathSegments.last;
      final body = await utf8.decoder.bind(request).join();
      final key = '${request.method} $path';
      calls[key] = body.isEmpty
          ? request.uri.queryParameters
          : jsonDecode(body);
      final result = switch (key) {
        'POST admin_overview' => {
          'since': '2026-12-25T01:02:03Z',
          'listings': {
            'total': 11,
            'visible': 8,
            'hidden': 3,
            'recent': 2,
            'free': 1,
          },
          'reports': {'pending': 3, 'resolved': 7},
          'students': {'total': 6, 'locked': 1, 'recent': 2},
          'latest_reports': [
            {'listing_id': 'l1', 'title': 'Sách', 'reason': 'fraud'},
          ],
          'latest_listings': [
            {
              'id': 'l1',
              'title': 'Sách',
              'owner_name': 'Anh',
              'sale_status': 'active',
              'is_hidden_by_admin': false,
            },
          ],
        },
        'POST admin_report_groups' => [
          {
            'id': 'l1',
            'title': 'Sách',
            'owner_name': 'Anh',
            'sale_status': 'active',
            'is_hidden_by_admin': false,
            'reports': [
              {'reason': 'wrong_category', 'note': 'Sai'},
              {'reason': 'spam'},
            ],
          },
        ],
        'POST admin_student_rows' => [
          {
            'id': 's1',
            'display_name': 'Anh',
            'email': 'a@example.com',
            'is_locked': false,
            'is_recent': true,
          },
        ],
        'POST admin_listing_rows' => [
          {
            'id': 'l1',
            'title': 'Giáo trình',
            'owner_name': 'Anh',
            'is_hidden_by_admin': true,
            'is_free': true,
            'is_recent': false,
            'sale_status': 'sold',
          },
        ],
        'GET categories' => [
          {'id': 'test', 'label': 'Danh mục', 'is_hidden': false},
        ],
        'PATCH categories' => {'id': 'test'},
        _ => null,
      };
      if (result == null) {
        request.response.statusCode = HttpStatus.noContent;
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(result));
      }
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test',
    );
    addTearDown(client.dispose);
    final repo = SupabaseAdminRepository(client);
    final overview = await repo.getOverview();
    expect(calls.keys, ['POST admin_overview']);
    expect(overview.counts[AdminMetric.free], 1);
    expect(overview.counts[AdminMetric.pending], 3);
    expect(overview.counts[AdminMetric.locked], 1);
    expect(overview.latestReports.single.reason, ReportReason.fraud);
    expect(overview.latestListings.single.id, 'l1');
    await repo.getReports(
      ReportStatus.resolved,
      since: overview.since,
      listingId: 'l1',
    );
    expect(calls['POST admin_report_groups'], {
      'report_status': 'resolved',
      'since_time': '2026-12-25T01:02:03.000Z',
      'target_id': 'l1',
    });
    await SupabaseReportRepository(client)
        .submit('l1', ReportReason.wrongCategory, 'Sai');
    expect(calls['POST submit_listing_report'], {
      'target_id': 'l1',
      'report_reason': 'wrong_category',
      'report_note': 'Sai',
    });
    final group = (await repo.getReports(ReportStatus.pending)).single;
    expect(calls['POST admin_report_groups'], {'report_status': 'pending'});
    expect(group.reports.first.reason, ReportReason.wrongCategory);
    expect(group.reports.last.note, isNull);
    await repo.processReports(group.listing.id, hide: true);
    expect(calls['POST admin_process_reports'], {
      'target_id': 'l1',
      'hide_listing': true,
    });
    final listing = (await repo.getListings()).single;
    expect(listing.isHidden, isTrue);
    expect(listing.isFree, isTrue);
    expect(listing.saleLabel, 'Đã bán');
    final account = (await repo.getAccounts()).single;
    expect(account.email, 'a@example.com');
    expect(account.isRecent, isTrue);
    await repo.setHidden(listing.id, false);
    await repo.setLocked(account.id, true);
    expect(calls['POST admin_set_hidden'], {
      'target_id': 'l1',
      'hidden': false,
    });
    expect(calls['POST admin_set_locked'], {'target_id': 's1', 'locked': true});
    final categories = repo.categories;
    expect((await categories.getActiveCategories()).single.id, 'test');
    expect(calls['GET categories']['is_hidden'], 'eq.false');
    await categories.addCategory(const Category(id: 'test', label: 'Danh mục'));
    expect(calls['POST categories'], {
      'id': 'test',
      'label': 'Danh mục',
      'is_hidden': false,
    });
    await categories.updateCategory(id: 'test', label: 'Mới', isHidden: true);
    expect(calls['PATCH categories'], {'label': 'Mới', 'is_hidden': true});
  });
}
