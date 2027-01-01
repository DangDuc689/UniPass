import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/profile/personal_stats.dart';
import 'package:unipass/features/profile/saved_controller.dart';
import 'package:unipass/features/profile/saved_listings_screen.dart';
import 'package:unipass/features/profile/saved_service.dart';

class _Service extends SavedService {
  _Service() : super('student');
  final rows = <String, SavedListing>{};
  Completer<void>? wait;
  int saves = 0;
  int calls = 0;
  bool offline = false;

  @override
  Future<SavedListing?> readOne(String listingId) async {
    if (offline) throw StateError('offline');
    return rows[listingId];
  }

  @override
  Future<List<SavedListing>> read() async {
    if (offline) throw StateError('offline');
    return rows.values.toList();
  }

  @override
  Future<void> save(String listingId) async {
    saves++;
    await wait?.future;
    if (offline) throw StateError('offline');
    rows[listingId] = SavedListing(
      listingId,
      DateTime(2027),
      title: 'Sách',
      price: 100,
    );
  }

  @override
  Future<void> remove(String listingId) async {
    rows.remove(listingId);
  }

  @override
  Future<Map<String, dynamic>> stats() async {
    calls++;
    if (offline) throw StateError('offline');
    return {
      'active_count': 1,
      'reserved_count': 2,
      'sold_count': 3,
      'gifted_count': 4,
      'total_views': null,
      'saved_count': 6,
      'conversation_count': 7,
    };
  }
}

void main() {
  late _Service service;
  late SavedController controller;
  setUp(() {
    service = _Service();
    controller = SavedController(service);
  });

  test('Bấm nhanh hai lần, tải lại khi đang lưu và tạo lại phiên', () async {
    service.wait = Completer();
    final save = controller.toggle('1');
    await controller.toggle('1');
    await controller.refresh();
    service.wait!.complete();
    await save;
    expect(service.saves, 1);
    expect(controller.items.single.title, 'Sách');
    await controller.toggle('2');
    controller.dispose();
    final next = SavedController(service);
    await next.refresh();
    expect(next.items.map((e) => e.id), ['1', '2']);
    next.dispose();
  });

  test('Lỗi ghi không đổi tim hoặc khóa nút vĩnh viễn', () async {
    service.offline = true;
    await expectLater(controller.toggle('1'), throwsStateError);
    expect(controller.busy('1'), isFalse);
    expect(controller.contains('1'), isFalse);
    controller.dispose();
  });

  test('Không giữ nội dung tin đã bán, gỡ, ẩn hoặc RLS trả null', () {
    for (final status in ['sold', 'removed', 'reserved', 'hidden', null]) {
      final item = SavedListing.fromRow({
        'listing_id': 'id',
        'created_at': '2027-01-01',
        'listings': status == null
            ? null
            : {
                'title': 'Ẩn',
                'price': 123,
                'sale_status': status == 'hidden' ? 'active' : status,
                'is_hidden_by_admin': status == 'hidden',
              },
      });
      expect(item.title, isNull);
      expect(item.price, isNull);
    }
  });

  Future<void> open(WidgetTester tester) async {
    await controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => controller.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SavedListingsScreen(
                    controller: controller,
                    repository: InMemoryExploreRepository(),
                  ),
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('Tin mờ không mở nhưng vẫn bỏ lưu được', (tester) async {
    service.rows['1'] = SavedListing('1', DateTime(2027));
    await open(tester);
    await tester.tap(find.text('Không còn bán'));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsNothing);
    await tester.tap(find.byTooltip('Bỏ lưu'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa lưu tin nào.'), findsOneWidget);
    expect(service.rows, isEmpty);
  });

  testWidgets('Chủ tin vừa bán khi danh sách đang mở', (tester) async {
    await service.save('1');
    await open(tester);
    service.rows['1'] = SavedListing('1', DateTime(2027));
    await tester.tap(find.text('Sách'));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsNothing);
    expect(find.text('Sách'), findsNothing);
    expect(find.text('Không còn bán'), findsOneWidget);
    await tester.tap(find.byTooltip('Bỏ lưu'));
    await tester.pumpAndSettle();
    expect(service.rows, isEmpty);
  });

  testWidgets('Tin bị bỏ lưu trên máy khác không mở được từ dòng cũ', (
    tester,
  ) async {
    await service.save('1');
    await open(tester);
    await service.remove('1');
    await tester.tap(find.text('Sách'));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsNothing);
    expect(find.text('Bạn chưa lưu tin nào.'), findsOneWidget);
  });

  testWidgets('Bỏ lưu tại chi tiết cập nhật lại danh sách', (tester) async {
    final id = createSampleExploreListings().first.id;
    await service.save(id);
    await open(tester);
    await tester.tap(find.text('Sách'));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Bỏ lưu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa lưu tin nào.'), findsOneWidget);
  });

  testWidgets('Đổi phiên đóng route đang hiển thị dữ liệu riêng', (
    tester,
  ) async {
    await service.save('1');
    await open(tester);
    expect(find.text('Sách'), findsOneWidget);
    controller.dispose();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(SavedListingsScreen), findsNothing);
    expect(find.text('Mở'), findsOneWidget);
  });

  testWidgets('Một RPC cho 7 chỉ số, thiếu #20 không ghi nhầm 0', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PersonalStats(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    for (final value in ['1', '2', '3', '4', '—', '6', '7']) {
      expect(find.text(value), findsOneWidget);
    }
    expect(service.calls, 1);
  });
}
