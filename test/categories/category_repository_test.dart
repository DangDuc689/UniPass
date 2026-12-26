import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:unipass/features/categories/data/category_repository.dart';
import 'package:unipass/features/categories/data/http_category_repository.dart';
import 'package:unipass/features/categories/models/category.dart';

import '../../tool/category_server.dart';

void main() {
  test('Nạp lại giữ mã duy nhất, tên đã sửa và trạng thái ẩn', () async {
    final repo = InMemoryCategoryRepository();
    await repo.updateCategory(
      id: 'textbooks',
      label: 'Sách cũ',
      isHidden: true,
    );
    repo.seed();
    repo.seed();
    final all = await repo.getAllCategories();
    expect(
      all.map((c) => c.id),
      unorderedEquals([
        'textbooks',
        'electronics',
        'household',
        'study_supplies',
        'fashion',
        'vehicles',
        'other',
      ]),
    );
    final books = all.singleWhere((c) => c.id == 'textbooks');
    expect(books.label, 'Sách cũ');
    expect(books.isHidden, isTrue);
    await expectLater(
      repo.addCategory(books),
      throwsA(isA<CategoryException>()),
    );
  });

  test('Từ chối tên trống, mã không hợp lệ và cập nhật mã chưa có', () async {
    final repo = InMemoryCategoryRepository();
    for (final item in const [
      Category(id: 'abc', label: '  '),
      Category(id: 'Thể thao', label: 'Thể thao'),
      Category(id: '', label: 'Khác'),
    ]) {
      await expectLater(
        repo.addCategory(item),
        throwsA(isA<CategoryException>()),
      );
    }
    await expectLater(
      repo.updateCategory(id: 'new', label: 'Mới', isHidden: false),
      throwsA(isA<CategoryException>()),
    );
  });

  group('Máy chủ danh mục cục bộ', () {
    late HttpServer server;
    late HttpCategoryRepository admin;
    late HttpCategoryRepository student;

    setUp(() async {
      const testToken = 'local-test-only';
      server = await startCategoryServer(adminToken: testToken);
      final uri = Uri.parse('http://127.0.0.1:${server.port}/categories');
      admin = HttpCategoryRepository(uri, token: testToken);
      student = HttpCategoryRepository(uri, token: 'student');
    });

    tearDown(() => server.close(force: true));

    test('Máy chủ từ chối đổi mã kể cả khi Admin gửi PUT trực tiếp', () async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final request = await client.putUrl(
        Uri.parse('${admin.endpoint}/textbooks'),
      );
      request.headers.set('Authorization', 'Bearer ${admin.token}');
      request.add(
        utf8.encode(
          jsonEncode({'id': 'new', 'label': 'Tên mới', 'isHidden': true}),
        ),
      );
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.badRequest);
      final first = (await admin.getAllCategories()).first;
      expect(first.id, 'textbooks');
      expect(first.label, 'Giáo trình');
      expect(first.isHidden, isFalse);
    });

    test(
      'Đăng tin và lọc dùng cùng mã, đổi tên giữ liên kết, ẩn rồi hiện lại',
      () async {
        const sports = Category(id: 'thethao', label: 'Thể thao');
        await admin.addCategory(sports);
        final options = await student.getActiveCategories();
        final listingCategoryId = options
            .singleWhere((c) => c.label == sports.label)
            .id;
        for (final hidden in [false, true, false]) {
          await admin.updateCategory(
            id: sports.id,
            label: 'Thể dục',
            isHidden: hidden,
          );
          final filters = await student.getActiveCategories();
          final match = filters.where((c) => c.id == listingCategoryId);
          expect(match.isEmpty, hidden);
          if (!hidden) expect(match.single.label, 'Thể dục');
          expect(
            (await admin.getAllCategories())
                .singleWhere((c) => c.id == sports.id)
                .isHidden,
            hidden,
          );
        }
      },
    );

    test(
      'Từ chối ghi từ sinh viên và khách dù tự khai vai trò Admin',
      () async {
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        for (final method in ['POST', 'PUT', 'DELETE']) {
          final uri = method == 'POST'
              ? student.endpoint
              : Uri.parse('${student.endpoint}/textbooks');
          final request = await client.openUrl(method, uri);
          if (method != 'DELETE') {
            request.headers.set('Authorization', 'Bearer student');
          }
          request.add(
            utf8.encode(
              jsonEncode({
                'role': 'admin',
                'id': 'new',
                'label': 'Khác',
                'isHidden': true,
              }),
            ),
          );
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.forbidden);
        }
        await expectLater(
          student.getAllCategories(),
          throwsA(isA<CategoryException>()),
        );
        final all = await admin.getAllCategories();
        expect(all.length, 7);
        expect(all.first.isHidden, isFalse);
      },
    );
  });
}
