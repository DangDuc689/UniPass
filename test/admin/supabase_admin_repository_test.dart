import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/admin/data/supabase_admin_repository.dart';
import 'package:unipass/features/categories/models/category.dart';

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
        'POST admin_students' => [
          {
            'id': 's1',
            'display_name': 'Anh',
            'email': 'a@example.com',
            'is_locked': false,
          },
        ],
        'POST admin_listings' => [
          {
            'id': 'l1',
            'title': 'Giáo trình',
            'owner_name': 'Anh',
            'is_hidden_by_admin': true,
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
    final listing = (await repo.getListings()).single;
    expect(listing.isHidden, isTrue);
    expect(listing.saleLabel, 'Đã bán');
    final account = (await repo.getAccounts()).single;
    expect(account.email, 'a@example.com');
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
