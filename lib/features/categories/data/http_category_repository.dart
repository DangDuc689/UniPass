import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/category.dart';
import 'category_repository.dart';

/// Kết nối với máy chủ thử nghiệm trong tool/category_server.dart.
class HttpCategoryRepository implements CategoryRepository {
  HttpCategoryRepository(this.endpoint, {this.token});

  final Uri endpoint;
  final String? token;

  @override
  Future<List<Category>> getActiveCategories() => _read(endpoint);

  @override
  Future<List<Category>> getAllCategories() =>
      _read(endpoint.replace(queryParameters: {'all': 'true'}));

  Future<List<Category>> _read(Uri uri) async {
    final data = await _request('GET', uri) as List<dynamic>;
    return [
      for (final item in data) Category.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> addCategory(Category category) async {
    await _request('POST', endpoint, category.toJson());
  }

  @override
  Future<void> updateCategory({
    required String id,
    required String label,
    required bool isHidden,
  }) async {
    await _request(
      'PUT',
      endpoint.replace(pathSegments: [...endpoint.pathSegments, id]),
      {'label': label, 'isHidden': isHidden},
    );
  }

  Future<Object?> _request(
    String method,
    Uri uri, [
    Map<String, Object>? data,
  ]) async {
    const timeout = Duration(seconds: 8);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri);
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (data != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(data)));
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      final body = text.isEmpty ? null : jsonDecode(text);
      if (response.statusCode >= 400) {
        throw CategoryException(
          body is String ? body : 'Không thể xử lý yêu cầu.',
        );
      }
      return body;
    } on IOException {
      throw const CategoryException('Không kết nối được máy chủ danh mục.');
    } on TimeoutException {
      throw const CategoryException('Máy chủ phản hồi chậm. Hãy thử lại.');
    } on FormatException {
      throw const CategoryException('Dữ liệu từ máy chủ không hợp lệ.');
    } finally {
      client.close(force: true);
    }
  }
}
