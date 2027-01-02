import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';
import 'package:unipass/features/profile/favorite_button.dart';
import 'package:unipass/features/profile/saved_controller.dart';
import 'package:unipass/features/profile/saved_service.dart';

class _Service implements SavedService {
  @override
  final String userId = 'viewer';
  final savedIds = <String>{};
  Completer<void>? delay;
  int requests = 0;

  @override
  Future<SavedListing?> readOne(String listingId) async =>
      savedIds.contains(listingId)
      ? SavedListing(listingId, DateTime(2027))
      : null;

  @override
  Future<List<SavedListing>> read() async => [
    for (final id in savedIds) SavedListing(id, DateTime(2027)),
  ];

  @override
  Future<void> save(String listingId) async {
    requests++;
    await delay?.future;
    savedIds.add(listingId);
  }

  @override
  Future<void> remove(String listingId) async {
    savedIds.remove(listingId);
  }

  @override
  Future<Map<String, dynamic>> stats() => throw UnimplementedError();
}

void main() {
  late _Service service;
  late SavedController controller;
  final listing = createSampleExploreListings().first;

  setUp(() async {
    service = _Service();
    controller = SavedController(service);
    await controller.refresh();
  });
  tearDown(() => controller.dispose());

  Future<void> explore(WidgetTester tester, ExploreListing item) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: CurrentUser(
          id: service.userId,
          child: Scaffold(
            body: ExploreScreen(
              repository: InMemoryExploreRepository(initialListings: [item]),
              saved: controller,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Lưu trên thẻ, bỏ lưu trong chi tiết và quay về Khám phá', (
    tester,
  ) async {
    await explore(tester, listing);
    await tester.tap(find.byTooltip('Lưu tin'));
    await tester.pumpAndSettle();
    expect(service.savedIds, {listing.id});
    expect(find.byType(ListingDetailScreen), findsNothing);

    await tester.tap(find.text(listing.title));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    await tester.tap(find.byTooltip('Báo cáo tin'));
    await tester.pumpAndSettle();
    expect(find.text('Gửi báo cáo'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(service.savedIds, {listing.id});
    await tester.tap(find.byTooltip('Bỏ lưu'));
    await tester.pumpAndSettle();
    expect(service.savedIds, isEmpty);

    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.byTooltip('Lưu tin'), findsOneWidget);
  });

  testWidgets('Thẻ miễn phí vẫn có thể lưu mà không che nhãn', (tester) async {
    final item = listing.copyWith(postType: ExplorePostType.sell, price: 0);
    await explore(tester, item);
    final badge = find.byKey(ValueKey('listing_card_free_badge_${item.id}'));
    final heart = find.byTooltip('Lưu tin');
    expect(tester.getRect(badge).overlaps(tester.getRect(heart)), isFalse);
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(service.savedIds, {item.id});
    expect(badge, findsOneWidget);
  });

  testWidgets('Chạm lại trong lúc lưu không mở thẻ hay gửi thêm yêu cầu', (
    tester,
  ) async {
    await explore(tester, listing);
    service.delay = Completer();
    await tester.tap(find.byType(FavoriteButton));
    await tester.pump();
    await tester.tap(find.byType(FavoriteButton));
    service.delay!.complete();
    await tester.pumpAndSettle();
    expect(service.requests, 1);
    expect(find.byType(ListingDetailScreen), findsNothing);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  testWidgets('Ẩn tim của chủ tin ở cả thẻ và chi tiết', (tester) async {
    await explore(tester, listing.copyWith(sellerId: service.userId));
    final heart = find.descendant(
      of: find.byType(FavoriteButton),
      matching: find.byType(IconButton),
    );
    expect(heart, findsNothing);
    await tester.tap(find.text(listing.title));
    await tester.pumpAndSettle();
    expect(find.byType(ListingDetailScreen), findsOneWidget);
    expect(heart, findsNothing);
    expect(find.byTooltip('Báo cáo tin'), findsNothing);
  });

  testWidgets('Không hiện tim khi chi tiết xác nhận tin đã bán', (
    tester,
  ) async {
    final repo = InMemoryExploreRepository(initialListings: [listing]);
    repo.updateSaleStatus(listing.id, ExploreSaleStatus.sold);
    await tester.pumpWidget(
      MaterialApp(
        home: ListingDetailScreen(
          listingId: listing.id,
          initialListing: listing,
          repository: repo,
          saved: controller,
        ),
      ),
    );
    expect(find.byType(FavoriteButton), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Món đồ này đã được bán'), findsOneWidget);
    expect(find.byType(FavoriteButton), findsNothing);
  });
}
