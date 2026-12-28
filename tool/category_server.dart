// Máy chủ cục bộ để kiểm thử trước khi nhóm chốt backend.
import 'dart:convert';
import 'dart:io';

import 'package:unipass/features/categories/data/category_repository.dart';
import 'package:unipass/features/categories/models/category.dart';

Future<void> main() async {
  final token = Platform.environment['UNIPASS_DEMO_ADMIN_TOKEN'];
  if (token == null || token.trim().isEmpty) {
    stderr.writeln('Cần đặt UNIPASS_DEMO_ADMIN_TOKEN để chạy thử.');
    exitCode = 1;
    return;
  }
  final server = await startCategoryServer(adminToken: token, port: 8077);
  stdout.writeln('http://${server.address.address}:${server.port}/categories');
}

/// Chỉ lắng nghe loopback. Quyền ghi không lấy từ vai trò client gửi lên.
Future<HttpServer> startCategoryServer({
  required String adminToken,
  int port = 0,
}) async {
  if (adminToken.trim().isEmpty) throw ArgumentError('Thiếu token thử nghiệm.');
  final store = InMemoryCategoryRepository();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  server.listen((request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    try {
      final path = request.uri.pathSegments;
      final admin =
          request.headers.value(HttpHeaders.authorizationHeader) ==
          'Bearer $adminToken';
      if (path.isEmpty || path.first != 'categories' || path.length > 2) {
        response.statusCode = HttpStatus.notFound;
      } else if (request.method == 'GET' &&
          path.length == 1 &&
          request.uri.queryParameters['all'] != 'true') {
        response.write(jsonEncode(await store.getActiveCategories()));
      } else if (!admin) {
        response.statusCode = HttpStatus.forbidden;
        response.write(
          jsonEncode('Chỉ quản trị viên được thực hiện thao tác này.'),
        );
      } else if (request.method == 'GET' && path.length == 1) {
        response.write(jsonEncode(await store.getAllCategories()));
      } else if (request.method == 'POST' && path.length == 1) {
        final data = await _readBody(request);
        if (data['id'] is! String) throw const FormatException();
        await store.addCategory(Category.fromJson(data));
        response.statusCode = HttpStatus.created;
      } else if (request.method == 'PUT' && path.length == 2) {
        final data = await _readBody(request);
        if (data.containsKey('id')) {
          throw const CategoryException('Không thể thay đổi mã danh mục.');
        }
        await store.updateCategory(
          id: path.last,
          label: data['label'] as String,
          isHidden: data['isHidden'] as bool,
        );
        response.statusCode = HttpStatus.noContent;
      } else {
        response.statusCode = HttpStatus.methodNotAllowed;
      }
    } on CategoryException catch (e) {
      response.statusCode = HttpStatus.badRequest;
      response.write(jsonEncode(e.message));
    } on FormatException {
      response.statusCode = HttpStatus.badRequest;
      response.write(jsonEncode('Dữ liệu danh mục không hợp lệ.'));
    } finally {
      await response.close();
    }
  });
  return server;
}

Future<Map<String, dynamic>> _readBody(HttpRequest request) async {
  final body = jsonDecode(await utf8.decoder.bind(request).join());
  if (body is! Map<String, dynamic> ||
      body['label'] is! String ||
      body['isHidden'] is! bool) {
    throw const FormatException();
  }
  return body;
}
