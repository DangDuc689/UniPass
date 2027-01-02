import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/features/notifications/notification_service.dart';

void main() {
  test(
    'SDK lọc đúng người, phân trang theo giờ và id, chỉ ghi is_read',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <Uri>[];
      final updates = <Object?>[];
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        final response = request.response;
        response.headers.contentType = ContentType.json;
        if (request.uri.path == '/auth/v1/token') {
          response.write(
            jsonEncode({
              'access_token': 'local-test',
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'local',
              'user': {
                'id': 'student',
                'aud': 'authenticated',
                'created_at': '2027-01-01T00:00:00Z',
              },
            }),
          );
        } else {
          requests.add(request.uri);
          switch (request.method) {
            case 'HEAD':
              response.headers.set('content-range', '*/44');
            case 'PATCH':
              updates.add(jsonDecode(body));
              if (request.uri.queryParameters.containsKey('id')) {
                response.write('{"id":"notice"}');
              } else {
                response.statusCode = HttpStatus.noContent;
              }
            case 'GET':
              response.write(
                jsonEncode([
                  {
                    'id': 'notice',
                    'type': 'sold',
                    'content': 'Tin đã bán',
                    'listing_id': null,
                    'is_read': false,
                    'created_at': '2027-01-02T03:04:05.123456Z',
                  },
                ]),
              );
          }
        }
        await response.close();
      });
      final client = SupabaseClient('http://127.0.0.1:${server.port}', 'local');
      addTearDown(client.dispose);
      await client.auth.signInWithPassword(
        email: 'student@example.test',
        password: 'local',
      );
      final service = NotificationService('student', client: client);
      final item = (await service.fetchNotifications()).single;
      expect(item.content, 'Tin đã bán');
      await service.fetchNotifications(before: item);
      expect(
        requests.last.queryParameters['or'],
        contains('created_at.eq.2027-01-02T03:04:05.123456Z,id.lt.notice'),
      );
      expect(
        requests.first.queryParameters['order'],
        'created_at.desc.nullslast,id.desc.nullslast',
      );
      expect(await service.getUnreadCount(), 44);
      await service.markAsRead('notice');
      expect(requests.last.queryParameters['id'], 'eq.notice');
      await service.markAllAsRead();
      expect(requests.last.queryParameters.containsKey('id'), isFalse);
      expect(updates, [
        {'is_read': true},
        {'is_read': true},
      ]);
      for (final uri in requests) {
        expect(uri.path, '/rest/v1/notifications');
        expect(uri.queryParameters['recipient_id'], 'eq.student');
      }
      for (final uri in requests.skip(2)) {
        expect(uri.queryParameters['is_read'], 'eq.false');
      }
      final other = NotificationService('other', client: client);
      await expectLater(other.fetchNotifications(), throwsStateError);
      expect(requests, hasLength(5));
    },
  );
}
