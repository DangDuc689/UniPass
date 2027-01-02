import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/notifications/app_notification.dart';
import 'package:unipass/features/notifications/notification_bell.dart';
import 'package:unipass/features/notifications/notification_controller.dart';
import 'package:unipass/features/notifications/notification_screen.dart';
import 'package:unipass/features/notifications/notification_service.dart';
import 'package:unipass/features/profile/saved_controller.dart';
import 'package:unipass/features/profile/saved_service.dart';

class _Service implements NotificationService {
  _Service([this.userId = 'buyer']);

  @override
  final String userId;
  final read = <String>{};
  bool offline = false;
  bool empty = false;
  int subscriptions = 0;
  final rows = {
    'match': 'Có tin phù hợp',
    'hidden': 'Tin của bạn bị ẩn',
    'sold': 'Tin đã bán',
  };

  @override
  Stream<void> watchNotifications() {
    subscriptions++;
    return const Stream.empty();
  }

  @override
  Future<List<AppNotification>> fetchNotifications({
    AppNotification? before,
    int limit = 31,
  }) async {
    if (offline) throw Exception();
    if (empty) return [];
    return [
      for (final entry in rows.entries)
        AppNotification(
          id: entry.key,
          content: entry.value,
          type: entry.key,
          listingId: entry.key == 'sold' ? 'missing' : 'listing_001',
          isRead: read.contains(entry.key),
          createdAt: DateTime(2025, 1, 2),
        ),
    ];
  }

  @override
  Future<int> getUnreadCount() async => empty ? 0 : rows.length - read.length;
  @override
  Future<void> markAsRead(String id) async {
    if (offline) throw Exception();
    read.add(id);
  }

  @override
  Future<void> markAllAsRead() async => read.addAll(rows.keys);
}

void main() {
  late _Service service;
  late NotificationController controller;
  late InMemoryExploreRepository repo;
  late bool openedMine;
  late SavedController saved;

  Future<void> show(WidgetTester t) async {
    openedMine = false;
    service = _Service();
    saved = SavedController(SavedService(service.userId));
    addTearDown(saved.dispose);
    controller = NotificationController(service)..start();
    repo = InMemoryExploreRepository(referenceTime: DateTime(2027));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => NotificationBell(
              controller: controller,
              onPressed: () => controller.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => NotificationScreen(
                    controller: controller,
                    repository: repo,
                    saved: saved,
                    onMyListings: () => openedMine = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    await t.tap(find.byTooltip('Thông báo'));
    await t.pumpAndSettle();
  }

  tearDown(() {
    if (!controller.isDisposed) controller.dispose();
  });

  testWidgets('Đọc trước khi mở tin, quay lại và đọc tất cả', (t) async {
    await show(t);
    await t.tap(find.text('Có tin phù hợp'));
    await t.pumpAndSettle();
    expect(service.read, {'match'});
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    expect(
      t.widget<ListingDetailScreen>(find.byType(ListingDetailScreen)).saved,
      same(saved),
    );
    await t.tap(find.byTooltip('Quay lại'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    await t.tap(find.byTooltip('Thông báo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Đánh dấu tất cả đã đọc'));
    await t.pumpAndSettle();
    expect(controller.unreadCount, 0);
    expect(service.subscriptions, 1);
    expect(find.byIcon(Icons.circle), findsNothing);
  });

  testWidgets('Tin không công khai ở lại danh sách, tin bị ẩn về Tin của tôi', (
    t,
  ) async {
    await show(t);
    await t.tap(find.text('Tin đã bán'));
    await t.pumpAndSettle();
    expect(find.text('Tin này không còn công khai.'), findsOneWidget);
    expect(find.byType(ListingDetailScreen), findsNothing);
    await t.tap(find.text('Tin của bạn bị ẩn'));
    await t.pumpAndSettle();
    expect(openedMine, isTrue);
    expect(find.byType(NotificationScreen), findsNothing);
    expect(service.read, {'sold', 'hidden'});
  });

  testWidgets('Lỗi đánh dấu không mở tin, kéo tải lại và thử lại khi rỗng', (
    t,
  ) async {
    await show(t);
    service.offline = true;
    await t.tap(find.text('Có tin phù hợp'));
    await t.pumpAndSettle();
    expect(service.read, isEmpty);
    expect(find.byType(ListingDetailScreen), findsNothing);
    await t.drag(find.byType(ListView), const Offset(0, 400));
    await t.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    service.offline = false;
    service.empty = true;
    await t.tap(find.text('Thử lại'));
    await t.pumpAndSettle();
    expect(find.text('Bạn chưa có thông báo nào.'), findsOneWidget);
  });

  testWidgets('Kết quả báo cáo chỉ mở chi tiết khi tin còn công khai', (
    t,
  ) async {
    await show(t);
    service.rows['report_processed'] = 'Đã xử lý báo cáo';
    await controller.refresh();
    await t.pumpAndSettle();
    repo.setAdminHidden('listing_001', true);
    await t.tap(find.text('Đã xử lý báo cáo'));
    await t.pumpAndSettle();
    expect(service.read, {'report_processed'});
    expect(find.text('Tin này không còn công khai.'), findsOneWidget);
    expect(find.byType(ListingDetailScreen), findsNothing);
    repo.setAdminHidden('listing_001', false);
    await t.tap(find.text('Đã xử lý báo cáo'));
    await t.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    expect(controller.unreadCount, 3);
  });

  testWidgets('Tin được hiện lại đưa chủ tin về Tin của tôi', (t) async {
    await show(t);
    service.rows['restored'] = 'Tin được hiện lại';
    await controller.refresh();
    await t.pumpAndSettle();
    await t.tap(find.text('Tin được hiện lại'));
    await t.pumpAndSettle();
    expect(service.read, {'restored'});
    expect(openedMine, isTrue);
    expect(find.byType(NotificationScreen), findsNothing);
    expect(find.byType(ListingDetailScreen), findsNothing);
  });

  testWidgets('Kết thúc phiên đóng trang thông báo', (t) async {
    await show(t);
    controller.dispose();
    await t.pumpAndSettle();
    expect(find.byType(NotificationScreen), findsNothing);
  });

  testWidgets('Đổi tài khoản khi đang mở chi tiết từ chuông', (t) async {
    await show(t);
    await t.tap(find.text('Có tin phù hợp'));
    await t.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);

    final previous = controller;
    previous.dispose();
    final other = _Service('other')..empty = true;
    controller = NotificationController(other)..start();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationBell(controller: controller, onPressed: () {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(ListingDetailScreen, skipOffstage: false), findsNothing);
    expect(find.byType(NotificationScreen, skipOffstage: false), findsNothing);
    expect(find.byTooltip('Thông báo'), findsOneWidget);
    expect(previous.items, isEmpty);
    expect(controller.unreadCount, 0);
    expect(other.subscriptions, 1);
    expect(t.takeException(), isNull);
  });
}
