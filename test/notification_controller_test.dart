import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:unipass/features/notifications/app_notification.dart';
import 'package:unipass/features/notifications/notification_controller.dart';
import 'package:unipass/features/notifications/notification_service.dart';

AppNotification _item(String id, {bool read = false}) => AppNotification(
  id: id,
  type: 'sold',
  content: 'Tin đã bán',
  isRead: read,
  createdAt: DateTime.utc(2027),
);

class _Service implements NotificationService {
  @override
  final userId = 'student';
  final rows = List.generate(32, (i) => _item('${99 - i}'));
  final events = StreamController<void>.broadcast(sync: true);
  int subscriptions = 0;
  int requests = 0;
  bool fail = false;
  Completer<void>? delay;
  Completer<void>? markDelay;

  @override
  Stream<void> watchNotifications() {
    subscriptions++;
    return events.stream;
  }

  @override
  Future<List<AppNotification>> fetchNotifications({
    AppNotification? before,
    int limit = 31,
  }) async {
    requests++;
    if (fail) throw StateError('Offline');
    final start = before == null
        ? 0
        : rows.indexWhere((row) => row.id == before.id) + 1;
    final page = rows.skip(start).take(limit).toList();
    if (delay != null) await delay!.future;
    return page;
  }

  @override
  Future<int> getUnreadCount() async => rows.where((e) => !e.isRead).length;

  @override
  Future<void> markAsRead(String id) async {
    if (fail) throw StateError('Offline');
    rows[rows.indexWhere((e) => e.id == id)] = _item(id, read: true);
  }

  @override
  Future<void> markAllAsRead() async {
    for (var i = 0; i < rows.length; i++) {
      rows[i] = _item(rows[i].id, read: true);
      events.add(null);
    }
    if (markDelay != null) await markDelay!.future;
  }
}

void main() {
  late _Service service;
  late NotificationController controller;
  setUp(() {
    service = _Service();
    controller = NotificationController(service);
  });
  tearDown(() async {
    if (!controller.isDisposed) controller.dispose();
    await service.events.close();
  });

  test('Đọc đúng thời gian và chấp nhận mã tin đã bị xóa', () {
    final item = AppNotification.fromRow({
      'id': '1',
      'type': 'report_processed',
      'content': 'Đã xử lý',
      'listing_id': null,
      'is_read': true,
      'created_at': '2027-01-02T00:00:00Z',
    });
    expect(item.listingId, isNull);
    expect(item.isRead, isTrue);
    expect(item.createdAt.toUtc(), DateTime.utc(2027, 1, 2));
  });

  test(
    'Đếm toàn bộ, tải thêm không trùng, giữ các trang sau khi đọc',
    () async {
      await controller.refresh();
      expect(controller.unreadCount, 32);
      expect(controller.items.length, 30);
      expect(controller.hasMore, isTrue);
      await Future.wait([controller.loadMore(), controller.loadMore()]);
      expect(controller.items.map((e) => e.id).toSet().length, 32);
      expect(controller.hasMore, isFalse);
      expect(await controller.markAsRead('68'), isTrue);
      expect(controller.items.last.isRead, isTrue);
      expect(controller.unreadCount, 31);
      expect(await controller.markAsRead('68'), isTrue);
      expect(controller.unreadCount, 31);
      expect(await controller.markAsRead('unknown'), isFalse);
    },
  );

  test(
    'Lỗi cập nhật không làm mất số chưa đọc, tải lại được sau lỗi',
    () async {
      await controller.refresh();
      service.fail = true;
      expect(await controller.markAsRead('99'), isFalse);
      await controller.refresh();
      expect(controller.error, isNotNull);
      expect(controller.items.first.isRead, isFalse);
      expect(controller.unreadCount, 32);
      service.fail = false;
      await controller.refresh();
      expect(controller.error, isNull);
    },
  );

  test(
    'Đã ghi thành công nhưng mất mạng khi tải lại vẫn cập nhật badge',
    () async {
      await controller.refresh();
      final mark = controller.markAsRead('99');
      service.fail = true;
      expect(await mark, isTrue);
      expect(controller.error, isNotNull);
      expect(controller.items.first.isRead, isTrue);
      expect(controller.unreadCount, 31);
      expect(await controller.markAllAsRead(), isTrue);
      expect(controller.items.every((e) => e.isRead), isTrue);
      expect(controller.unreadCount, 0);
    },
  );

  test('Đánh dấu tất cả không ghi đè thông báo đến sau khi ghi', () async {
    await controller.refresh();
    service.markDelay = Completer<void>();
    final mark = controller.markAllAsRead();
    service.rows.insert(0, _item('new'));
    await controller.refresh();
    service.fail = true;
    service.markDelay!.complete();
    expect(await mark, isTrue);
    expect(controller.unreadCount, 1);
    expect(controller.items.first.id, 'new');
    expect(controller.items.first.isRead, isFalse);
  });

  testWidgets('Một đăng ký, gộp sự kiện và hủy khi kết thúc phiên', (
    tester,
  ) async {
    controller.start();
    controller.start();
    await tester.pump();
    expect(service.subscriptions, 1);
    service.events.addError(StateError('Offline'));
    expect(controller.unreadCount, 32);
    service.rows.insert(0, _item('new'));
    service.events.add(null);
    service.events.add(null);
    await tester.pump(const Duration(milliseconds: 200));
    expect(service.requests, 2);
    expect(controller.unreadCount, 33);
    expect(await controller.markAllAsRead(), isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(service.requests, 3);
    expect(controller.unreadCount, 0);
    expect(controller.items.every((e) => e.isRead), isTrue);
    service.events.add(null);
    controller.dispose();
    await tester.pump(const Duration(milliseconds: 200));
    expect(service.events.hasListener, isFalse);
    expect(service.requests, 3);
  });

  test('Bỏ qua dữ liệu cũ khi tải chậm hoặc đã đổi phiên', () async {
    final delayed = Completer<void>();
    service.delay = delayed;
    final first = controller.refresh();
    service.delay = null;
    service.rows.insert(0, _item('new'));
    await controller.refresh();
    delayed.complete();
    await first;
    expect(controller.items.first.id, 'new');

    service.delay = Completer<void>();
    final last = controller.loadMore();
    controller.dispose();
    service.delay!.complete();
    await last;
    expect(controller.items, isEmpty);
    expect(controller.unreadCount, 0);
  });
}
