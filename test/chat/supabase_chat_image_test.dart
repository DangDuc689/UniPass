import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/chat/data/supabase_chat_repository.dart';
import 'package:unipass/features/chat/models/chat_models.dart';

void main() {
  test(
    'SDK gửi tệp JPEG lên Storage, messages chỉ chứa đường dẫn và nội dung',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final photo = ChatImage(
        await File('assets/explore/calculus.jpg').readAsBytes(),
      );
      const bucket = '/storage/v1/object/unipass-chat-images';
      String? uploadPath;
      String? downloadPath;
      String? upload;
      Map<String, dynamic>? message;
      var failInsert = false;
      List<dynamic>? removed;
      server.listen((request) async {
        final path = request.uri.path;
        final bytes = await request.fold<List<int>>(
          [],
          (data, chunk) => data..addAll(chunk),
        );
        final response = request.response;
        response.headers.contentType = ContentType.json;
        if (request.method == 'POST' && path.startsWith('$bucket/')) {
          uploadPath = path.substring(bucket.length + 1);
          // Latin-1 ánh xạ từng byte để kiểm tra phần nhị phân trong multipart.
          upload = latin1.decode(bytes);
          response.write(jsonEncode({'Key': uploadPath}));
        } else if (request.method == 'POST' && path == '/rest/v1/messages') {
          message = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          if (failInsert) {
            response.statusCode = 403;
            response.write(jsonEncode({'code': '42501', 'message': 'denied'}));
          } else {
            response.write(jsonEncode({'id': 'm1', ...?message}));
          }
        } else if (request.method == 'GET' && path.startsWith('$bucket/')) {
          downloadPath = path.substring(bucket.length + 1);
          response.headers.contentType = ContentType('image', 'jpeg');
          response.add(photo.bytes);
        } else if (request.method == 'DELETE' && path == bucket) {
          removed = jsonDecode(utf8.decode(bytes))['prefixes'] as List;
          response.write('[]');
        } else {
          response.statusCode = 404;
          response.write('{}');
        }
        await response.close();
      });
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'local-test',
      );
      addTearDown(client.dispose);
      final repo = SupabaseChatRepository(client, userId: 'buyer');
      final sent = await repo.sendMessage(
        conversationId: 'chat',
        body: 'Bìa sách',
        image: photo,
      );
      expect(uploadPath, matches(RegExp(r'^chat/buyer/[0-9]+\.jpg$')));
      expect(upload, contains('image/jpeg'));
      expect(upload!.contains(latin1.decode(photo.bytes)), isTrue);
      expect(message, {
        'conversation_id': 'chat',
        'sender_id': 'buyer',
        'body': '[Hình ảnh] Bìa sách',
        'image_path': uploadPath,
      });
      expect(await repo.downloadChatImage(sent.imagePath!), photo.bytes);
      expect(downloadPath, uploadPath);
      expect(removed, isNull);
      failInsert = true;
      await expectLater(
        repo.sendMessage(conversationId: 'chat', body: '', image: photo),
        throwsA(isA<ChatPermissionException>()),
      );
      expect(removed, [uploadPath]);
    },
  );
}
