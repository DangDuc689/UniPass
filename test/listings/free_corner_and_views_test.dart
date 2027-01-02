import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/features/chat/conversation_screen.dart';
import 'package:unipass/features/chat/data/in_memory_chat_repository.dart';
import 'package:unipass/features/chat/logic/chat_formatters.dart';
import 'package:unipass/features/chat/models/chat_models.dart';
import 'package:unipass/features/explore/data/listing_explore_repository.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/listing_card.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/logic/explore_formatters.dart';
import 'package:unipass/features/explore/logic/explore_query_engine.dart';
import 'package:unipass/features/explore/models/explore_models.dart';
import 'package:unipass/features/listings/listings.dart';

final Uint8List _kSamplePngBytes = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

class _FakeGalleryPicker implements ListingGalleryPicker {
  @override
  Future<List<PickedListingImage>> pickImagesFromGallery() async {
    return [PickedListingImage(name: 'sach_tang.png', bytes: _kSamplePngBytes)];
  }
}

class _InstantImageUploader implements ListingImageUploader {
  @override
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  }) async {
    final key = 'local://test/free_$sourceName';
    ListingLocalImageCache.put(key, bytes);
    return key;
  }
}

void main() {
  setUp(() {
    ListingLocalImageCache.put('local://test/cover.png', _kSamplePngBytes);
  });

  group('Biểu mẫu Cho tặng miễn phí (Issue #20)', () {
    testWidgets(
      'Bật công tắc đặt giá về 0 và khóa ô giá; tắt công tắc chặn nhập 0; tin Tìm mua ẩn công tắc',
      (tester) async {
        final repo = InMemoryListingRepository(
          initialListings: const [],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'seller_1', displayName: 'Sinh viên A'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ListingFormScreen(
              mode: ListingFormMode.create,
              repository: repo,
              galleryPicker: _FakeGalleryPicker(),
              imageUploader: _InstantImageUploader(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Công tắc hiển thị ở tin Đăng bán.
        final freeSwitchFinder = find.byKey(
          const Key('listing_free_gift_switch'),
        );
        expect(freeSwitchFinder, findsOneWidget);

        // Chuyển sang Tìm mua -> ẩn công tắc Cho tặng miễn phí.
        await tester.tap(find.text('Tìm mua'));
        await tester.pumpAndSettle();
        expect(freeSwitchFinder, findsNothing);

        // Quay lại Đăng bán -> công tắc hiện lại.
        await tester.tap(find.text('Đăng bán'));
        await tester.pumpAndSettle();
        expect(freeSwitchFinder, findsOneWidget);

        // Tắt công tắc nhưng gõ tay giá 0 -> chặn và báo lỗi.
        final priceTextFieldFinder = find.descendant(
          of: find.byKey(const Key('listing_price_field')),
          matching: find.byType(TextField),
        );
        await tester.enterText(priceTextFieldFinder, '0');
        await tester.pump();
        expect(
          find.text('Giá bán phải lớn hơn 0 hoặc bật Cho tặng miễn phí'),
          findsOneWidget,
        );

        // Bật công tắc Cho tặng miễn phí -> giá về 0, khóa ô giá và xóa lỗi.
        await tester.ensureVisible(freeSwitchFinder);
        await tester.pumpAndSettle();
        await tester.tap(freeSwitchFinder);
        await tester.pumpAndSettle();

        final lockedPriceField = tester.widget<TextField>(priceTextFieldFinder);
        expect(lockedPriceField.enabled, isFalse);
        expect(lockedPriceField.controller!.text, '0');
        expect(
          find.text('Giá bán phải lớn hơn 0 hoặc bật Cho tặng miễn phí'),
          findsNothing,
        );

        // Điền đủ thông tin và đăng tin miễn phí.
        await tester.ensureVisible(find.text('Thêm ảnh'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thêm ảnh'));
        await tester.pumpAndSettle();

        final allFields = find.byType(TextField);
        await tester.enterText(allFields.at(0), 'Sách Giải tích tặng bạn mới');
        await tester.enterText(
          allFields.at(2),
          'Sách còn sạch đẹp, mình tặng lại cho bạn nào cần.',
        );

        await tester.tap(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.text('Đăng tin'),
          ),
        );
        await tester.pumpAndSettle();

        final owned = await repo.getListingsByOwner('seller_1');
        expect(owned, hasLength(1));
        expect(owned.single.postType, ListingPostType.sell);
        expect(owned.single.price, 0);
        expect(owned.single.isFree, isTrue);
      },
    );

    testWidgets(
      'Sửa tin miễn phí mặc định bật công tắc và khóa ô giá; tắt công tắc nhập giá mới sẽ hết miễn phí',
      (tester) async {
        final now = DateTime(2027, 1, 1, 9);
        final freeListing = Listing(
          id: 'free_1',
          postType: ListingPostType.sell,
          title: 'Đèn học tặng miễn phí',
          categoryId: 'household',
          price: 0,
          condition: ListingCondition.good,
          description: 'Đèn vẫn sáng tốt, tặng lại cho sinh viên KTX.',
          imageUrls: const ['local://test/cover.png'],
          ownerId: 'seller_1',
          ownerName: 'Sinh viên A',
          saleStatus: ListingSaleStatus.active,
          createdAt: now,
          updatedAt: now,
        );

        final repo = InMemoryListingRepository(
          initialListings: [freeListing],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'seller_1', displayName: 'Sinh viên A'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ListingFormScreen(
              mode: ListingFormMode.edit,
              existingListing: freeListing,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final switchWidget = tester.widget<Switch>(
          find.byKey(const Key('listing_free_gift_switch')),
        );
        expect(switchWidget.value, isTrue);

        final priceTextFieldFinder = find.descendant(
          of: find.byKey(const Key('listing_price_field')),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(priceTextFieldFinder).enabled, isFalse);
        expect(
          tester.widget<TextField>(priceTextFieldFinder).controller!.text,
          '0',
        );

        // Tắt công tắc và nhập giá 75.000 -> lưu thành công thành tin có giá.
        await tester.tap(find.byKey(const Key('listing_free_gift_switch')));
        await tester.pumpAndSettle();

        expect(tester.widget<TextField>(priceTextFieldFinder).enabled, isTrue);
        await tester.enterText(priceTextFieldFinder, '75000');
        await tester.pump();

        await tester.tap(find.text('Lưu thay đổi'));
        await tester.pumpAndSettle();

        final updated = (await repo.getListingsByOwner('seller_1')).single;
        expect(updated.price, 75000);
        expect(updated.isFree, isFalse);
      },
    );
  });

  group('Tab Miễn phí ở Khám phá và hiển thị nhãn Miễn phí', () {
    test(
      'filterAndSortListings với onlyFree chỉ lấy tin bán giá 0, loại tin Tìm mua giá 0 và bỏ lọc giá',
      () {
        final now = DateTime(2027, 1, 1, 12);
        final items = [
          ExploreListing(
            id: 'sell_free_old',
            postType: ExplorePostType.sell,
            title: 'Tặng sách Giải tích 1',
            categoryId: 'textbooks',
            price: 0,
            condition: ExploreListingCondition.good,
            description: 'Tặng sách.',
            imageUrls: const ['assets/explore/calculus.jpg'],
            sellerId: 'u1',
            sellerName: 'Lan',
            createdAt: now.subtract(const Duration(hours: 2)),
          ),
          ExploreListing(
            id: 'sell_free_new',
            postType: ExplorePostType.sell,
            title: 'Tặng đèn học',
            categoryId: 'household',
            price: 0,
            condition: ExploreListingCondition.likeNew,
            description: 'Tặng đèn.',
            imageUrls: const ['assets/explore/desk_lamp.jpg'],
            sellerId: 'u2',
            sellerName: 'Minh',
            createdAt: now.subtract(const Duration(minutes: 10)),
          ),
          ExploreListing(
            id: 'sell_paid',
            postType: ExplorePostType.sell,
            title: 'Tai nghe có giá',
            categoryId: 'electronics',
            price: 150000,
            condition: ExploreListingCondition.good,
            description: 'Bán tai nghe.',
            imageUrls: const ['assets/explore/headphones.jpg'],
            sellerId: 'u3',
            sellerName: 'Nam',
            createdAt: now,
          ),
          ExploreListing(
            id: 'buy_zero',
            postType: ExplorePostType.buy,
            title: 'Tìm mua giáo trình giá thỏa thuận',
            categoryId: 'textbooks',
            price: 0,
            condition: ExploreListingCondition.good,
            description: 'Cần tìm mua.',
            imageUrls: const ['assets/explore/calculus.jpg'],
            sellerId: 'u4',
            sellerName: 'Vy',
            createdAt: now,
          ),
        ];

        final freeResult = filterAndSortListings(
          items,
          const ExploreFilter(
            onlyFree: true,
            minPrice: 50000,
            maxPrice: 100000,
            sortOrder: ExploreSortOrder.priceAsc,
          ),
        );
        expect(freeResult.map((e) => e.id).toList(), [
          'sell_free_new',
          'sell_free_old',
        ]);

        // Format giá: tin bán giá 0 hiện Miễn phí, tin Tìm mua giá 0 giữ 0 đ.
        expect(formatExploreListingPrice(items[0]), 'Miễn phí');
        expect(formatExploreListingPrice(items[3]), '0 đ');
      },
    );

    testWidgets(
      'Tin cho tặng hiện ở cả Đang bán và Miễn phí kèm nhãn Miễn phí; tab Miễn phí ẩn lọc giá và sắp xếp; Tìm mua giá 0 không lọt vào Miễn phí',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2027, 1, 1, 12);
        final listingRepo = InMemoryListingRepository(
          initialListings: [
            Listing(
              id: 'gift_1',
              postType: ListingPostType.sell,
              title: 'Áo khoác đồng phục tặng',
              categoryId: 'other',
              price: 0,
              condition: ListingCondition.good,
              description: 'Tặng lại cho bạn cần dùng.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'seller_1',
              ownerName: 'Sinh viên A',
              saleStatus: ListingSaleStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
            Listing(
              id: 'paid_1',
              postType: ListingPostType.sell,
              title: 'Giáo trình Vật lý',
              categoryId: 'textbooks',
              price: 60000,
              condition: ListingCondition.likeNew,
              description: 'Sách sạch đẹp, không gạch xóa.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'seller_1',
              ownerName: 'Sinh viên A',
              saleStatus: ListingSaleStatus.active,
              createdAt: now.subtract(const Duration(minutes: 5)),
              updatedAt: now.subtract(const Duration(minutes: 5)),
            ),
            Listing(
              id: 'buy_zero',
              postType: ListingPostType.buy,
              title: 'Tìm mua tài liệu nhập môn',
              categoryId: 'textbooks',
              price: 0,
              condition: ListingCondition.good,
              description: 'Mình cần tìm tài liệu nhập môn.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'seller_2',
              ownerName: 'Sinh viên B',
              saleStatus: ListingSaleStatus.active,
              createdAt: now.subtract(const Duration(minutes: 10)),
              updatedAt: now.subtract(const Duration(minutes: 10)),
            ),
          ],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'seller_1', displayName: 'Sinh viên A'),
        );
        final exploreRepo = ListingExploreRepository(listingRepo);

        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'buyer_1',
              child: Scaffold(
                body: ExploreScreen(
                  repository: exploreRepo,
                  nowProvider: () => now,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab Đang bán chứa cả tin miễn phí và tin có giá, tin miễn phí có nhãn Miễn phí.
        expect(find.text('Áo khoác đồng phục tặng'), findsOneWidget);
        expect(find.text('Giáo trình Vật lý'), findsOneWidget);
        expect(find.text('Tìm mua tài liệu nhập môn'), findsNothing);
        expect(
          find.byKey(const ValueKey('listing_card_free_badge_gift_1')),
          findsOneWidget,
        );
        expect(find.text('0 đ'), findsNothing);
        expect(find.byKey(const Key('explore_sort_button')), findsOneWidget);

        // Chuyển sang tab Miễn phí -> chỉ hiện tin bán giá 0, không có tin trả phí hay Tìm mua giá 0.
        await tester.tap(find.byKey(const Key('explore_tab_free')));
        await tester.pumpAndSettle();

        expect(find.byType(ListingCard), findsOneWidget);
        expect(find.text('Áo khoác đồng phục tặng'), findsOneWidget);
        expect(find.text('Giáo trình Vật lý'), findsNothing);
        expect(find.text('Tìm mua tài liệu nhập môn'), findsNothing);
        expect(
          find.byKey(const ValueKey('listing_card_free_badge_gift_1')),
          findsOneWidget,
        );

        // Ở tab Miễn phí: ẩn nút Sắp xếp ở header và ẩn Khoảng giá + Sắp xếp trong Bộ lọc.
        expect(find.byKey(const Key('explore_sort_button')), findsNothing);

        await tester.tap(find.byKey(const Key('explore_filter_button')));
        await tester.pumpAndSettle();

        expect(find.text('Danh mục'), findsOneWidget);
        expect(find.text('Khoảng giá (đ)'), findsNothing);
        expect(find.byKey(const Key('filter_min_price_field')), findsNothing);
        expect(find.byKey(const Key('filter_max_price_field')), findsNothing);
        expect(find.text('Sắp xếp'), findsNothing);

        // Đóng bộ lọc.
        await tester.tap(find.byKey(const Key('filter_apply_button')));
        await tester.pumpAndSettle();

        // Đổi tin cho tặng sang có giá 50.000 -> biến mất khỏi tab Miễn phí, vẫn còn ở Đang bán.
        await listingRepo.updateListing(
          listingId: 'gift_1',
          input: const UpdateListingInput(
            title: 'Áo khoác đồng phục tặng',
            categoryId: 'other',
            price: 50000,
            condition: ListingCondition.good,
            description: 'Tặng lại cho bạn cần dùng.',
            imageUrls: ['local://test/cover.png'],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chưa có đồ miễn phí'), findsOneWidget);
        expect(find.byType(ListingCard), findsNothing);

        await tester.tap(find.byKey(const Key('explore_tab_sell')));
        await tester.pumpAndSettle();
        expect(find.text('Áo khoác đồng phục tặng'), findsOneWidget);
        expect(find.text('50.000 đ'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('listing_card_free_badge_gift_1')),
          findsNothing,
        );
      },
    );
  });

  group('Lượt xem tin (1 người = 1 view — Repository, Chi tiết tin & Tin của tôi)', () {
    test(
      'Cùng một tài khoản mở nhiều lần chỉ tính 1 lượt; tài khoản khác mới tăng thêm; chủ tin không tăng; tin ẩn/gỡ không tăng; tổng lượt xem khớp Tin của tôi',
      () async {
        final now = DateTime(2027, 1, 1, 10);

        final repo = InMemoryListingRepository(
          initialListings: [
            Listing(
              id: 'item_1',
              postType: ListingPostType.sell,
              title: 'Sách Giải tích miễn phí',
              categoryId: 'textbooks',
              price: 0,
              condition: ListingCondition.good,
              description: 'Tặng sinh viên năm nhất.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'owner_a',
              ownerName: 'Chủ tin A',
              saleStatus: ListingSaleStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
            Listing(
              id: 'item_2',
              postType: ListingPostType.sell,
              title: 'Tin sẽ bị gỡ',
              categoryId: 'textbooks',
              price: 50000,
              condition: ListingCondition.good,
              description: 'Tin mẫu kiểm tra tổng lượt xem.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'owner_a',
              ownerName: 'Chủ tin A',
              saleStatus: ListingSaleStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
          ],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'owner_a', displayName: 'Chủ tin A'),
        );

        // Chủ tin tự mở -> không tăng.
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'owner_a'),
          0,
        );

        // Tài khoản B mở 3 lần -> chỉ tính 1 lượt duy nhất.
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_b'),
          1,
        );
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_b'),
          1,
        );
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_b'),
          1,
        );

        // Tài khoản C khác mở -> tăng thêm 1 thành 2; mở lại vẫn là 2.
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_c'),
          2,
        );
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_c'),
          2,
        );

        // Tin bị ẩn không tăng lượt xem dù có tài khoản mới D mở.
        await repo.setAdminHidden(listingId: 'item_1', isHidden: true);
        expect(
          await repo.recordListingView('item_1', viewerUserId: 'viewer_d'),
          0,
        );
        await repo.setAdminHidden(listingId: 'item_1', isHidden: false);

        // Tin thứ hai có 1 lượt xem -> tổng của chủ tin là 3; sau khi gỡ tin thứ hai -> còn 2.
        expect(
          await repo.recordListingView('item_2', viewerUserId: 'viewer_b'),
          1,
        );
        expect(await repo.getOwnerTotalViews('owner_a'), 3);

        await repo.removeListing('item_2');
        expect(await repo.getOwnerTotalViews('owner_a'), 2);
        expect(
          await repo.recordListingView('item_2', viewerUserId: 'viewer_c'),
          0,
        );
      },
    );

    testWidgets(
      'Chi tiết tin và Tin của tôi hiển thị chữ Miễn phí và số lượt xem theo cơ chế 1 người = 1 view',
      (tester) async {
        final now = DateTime(2027, 1, 1, 10);
        final listingRepo = InMemoryListingRepository(
          initialListings: [
            Listing(
              id: 'gift_views',
              postType: ListingPostType.sell,
              title: 'Bộ đề ôn thi miễn phí',
              categoryId: 'textbooks',
              price: 0,
              condition: ListingCondition.likeNew,
              description: 'Tặng kèm ghi chú bài giải chi tiết.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'owner_a',
              ownerName: 'Chủ tin A',
              saleStatus: ListingSaleStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
          ],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'owner_a', displayName: 'Chủ tin A'),
        );
        final exploreRepo = ListingExploreRepository(listingRepo);

        // 1. Tài khoản B mở Chi tiết tin lần 1 -> tăng lên 1 lượt xem, hiện Miễn phí.
        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'buyer_b',
              child: ListingDetailScreen(
                listingId: 'gift_views',
                repository: exploreRepo,
                nowProvider: () => now,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 đ'), findsNothing);
        expect(find.text('Miễn phí'), findsWidgets);
        expect(
          find.descendant(
            of: find.byKey(const Key('detail_view_count')),
            matching: find.text('1 lượt xem'),
          ),
          findsOneWidget,
        );

        // 2. Tài khoản B mở lại lần 2 -> vẫn 1 lượt xem.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'buyer_b',
              child: ListingDetailScreen(
                listingId: 'gift_views',
                repository: exploreRepo,
                nowProvider: () => now.add(const Duration(days: 1)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('detail_view_count')),
            matching: find.text('1 lượt xem'),
          ),
          findsOneWidget,
        );

        // 3. Chủ tin tự mở -> vẫn 1 lượt xem.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'owner_a',
              child: ListingDetailScreen(
                listingId: 'gift_views',
                repository: exploreRepo,
                nowProvider: () => now.add(const Duration(days: 1)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('detail_view_count')),
            matching: find.text('1 lượt xem'),
          ),
          findsOneWidget,
        );

        // 4. Tài khoản C khác mở -> tăng thành 2 lượt xem.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'buyer_c',
              child: ListingDetailScreen(
                listingId: 'gift_views',
                repository: exploreRepo,
                nowProvider: () => now.add(const Duration(days: 1)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('detail_view_count')),
            matching: find.text('2 lượt xem'),
          ),
          findsOneWidget,
        );

        // 5. Mở Tin của tôi của chủ tin -> thấy chữ Miễn phí và 2 lượt xem.
        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'owner_a',
              child: Scaffold(body: MyListingsScreen(repository: listingRepo)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 đ'), findsNothing);
        expect(
          find.byKey(const ValueKey('listing_free_badge_gift_views')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('listing_views_gift_views')),
            matching: find.text('2 lượt xem'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('Kiểm thử hồi quy 4 lỗi bổ sung của Issue #20', () {
    testWidgets(
      'Lỗi 1: Thanh thông tin món đồ ghim đầu màn Trò chuyện hiển thị Miễn phí cho tin bán giá 0 và 0 đ cho tin Tìm mua giá 0',
      (tester) async {
        expect(formatChatPrice(0, postType: ChatPostType.sell), 'Miễn phí');
        expect(formatChatPrice(0, postType: ChatPostType.buy), '0 đ');
        expect(formatChatPrice(50000, postType: ChatPostType.sell), '50.000 đ');

        final store = InMemoryChatStore(
          users: const {
            'seller_1': InMemoryChatUser(
              id: 'seller_1',
              displayName: 'Lê Quang Dũng',
            ),
            'buyer_1': InMemoryChatUser(
              id: 'buyer_1',
              displayName: 'Nguyễn Minh Quân',
            ),
          },
          listings: const {
            'free_ac': InMemoryChatListing(
              id: 'free_ac',
              title: 'Máy lạnh tặng',
              price: 0,
              postType: ChatPostType.sell,
              ownerId: 'seller_1',
            ),
            'buy_zero_item': InMemoryChatListing(
              id: 'buy_zero_item',
              title: 'Tìm mua giáo trình',
              price: 0,
              postType: ChatPostType.buy,
              ownerId: 'seller_1',
            ),
          },
        );
        final buyerChatRepo = InMemoryChatRepository(
          store: store,
          currentUserId: 'buyer_1',
        );

        final freeConv = await buyerChatRepo.openOrCreateConversation(
          const ChatStartRequest(
            listingId: 'free_ac',
            sellerId: 'seller_1',
            listingTitle: 'Máy lạnh tặng',
            listingPrice: 0,
            listingPostType: ChatPostType.sell,
            sellerName: 'Lê Quang Dũng',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ConversationScreen(
              conversation: freeConv,
              repository: buyerChatRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Miễn phí'), findsOneWidget);
        expect(find.text('0 đ'), findsNothing);

        final buyConv = await buyerChatRepo.openOrCreateConversation(
          const ChatStartRequest(
            listingId: 'buy_zero_item',
            sellerId: 'seller_1',
            listingTitle: 'Tìm mua giáo trình',
            listingPrice: 0,
            listingPostType: ChatPostType.buy,
            sellerName: 'Lê Quang Dũng',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ConversationScreen(
              conversation: buyConv,
              repository: buyerChatRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 đ'), findsOneWidget);
        expect(find.text('Miễn phí'), findsNothing);
      },
    );

    testWidgets(
      'Lỗi 2: Đổi qua lại Đăng bán <-> Tìm mua với giá 0 tự xóa lỗi đỏ và báo lỗi lại ngay',
      (tester) async {
        final repo = InMemoryListingRepository(
          initialListings: const [],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'seller_1', displayName: 'Sinh viên A'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ListingFormScreen(
              mode: ListingFormMode.create,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final priceField = find.descendant(
          of: find.byKey(const Key('listing_price_field')),
          matching: find.byType(TextField),
        );
        const zeroSellError =
            'Giá bán phải lớn hơn 0 hoặc bật Cho tặng miễn phí';

        // 1. Nhập 0 ở Đăng bán -> hiện lỗi đỏ.
        await tester.enterText(priceField, '0');
        await tester.pump();
        expect(find.text(zeroSellError), findsOneWidget);

        // 2. Chuyển sang Tìm mua -> công tắc ẩn và lỗi đỏ biến mất ngay.
        await tester.ensureVisible(find.text('Tìm mua'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tìm mua'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('listing_free_gift_switch')), findsNothing);
        expect(find.text(zeroSellError), findsNothing);

        // 3. Chuyển ngược về Đăng bán khi ô giá vẫn là 0 -> báo lỗi lại ngay.
        await tester.ensureVisible(find.text('Đăng bán'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đăng bán'));
        await tester.pumpAndSettle();
        expect(find.text(zeroSellError), findsOneWidget);
      },
    );

    testWidgets(
      'Lỗi 3: Đổi Trạng thái bán tại Tin của tôi giữ nguyên số lượt xem, không nháy về 0',
      (tester) async {
        final now = DateTime(2027, 1, 2, 10);
        final repo = _ZeroViewOnUpdateListingRepository(
          initialListings: [
            Listing(
              id: 'viewed_item',
              postType: ListingPostType.sell,
              title: 'Giáo trình có sẵn lượt xem',
              categoryId: 'textbooks',
              price: 70000,
              condition: ListingCondition.likeNew,
              description: 'Sách sạch đẹp.',
              imageUrls: const ['local://test/cover.png'],
              ownerId: 'owner_a',
              ownerName: 'Chủ tin A',
              saleStatus: ListingSaleStatus.active,
              viewCount: 5,
              createdAt: now,
              updatedAt: now,
            ),
          ],
          currentOwnerProvider: () =>
              const ListingOwner(id: 'owner_a', displayName: 'Chủ tin A'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: CurrentUser(
              id: 'owner_a',
              child: Scaffold(body: MyListingsScreen(repository: repo)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 lượt xem'), findsOneWidget);

        // Bấm đổi sang Đã giữ chỗ: kiểm tra ngay ở frame cập nhật đầu tiên không bị tụt về 0.
        await tester.tap(
          find.byKey(const ValueKey('listing_status_viewed_item_reserved')),
        );
        await tester.pump();
        expect(find.text('0 lượt xem'), findsNothing);
        expect(find.text('5 lượt xem'), findsOneWidget);

        await tester.pumpAndSettle();
        expect(find.text('0 lượt xem'), findsNothing);
        expect(find.text('5 lượt xem'), findsOneWidget);
      },
    );

    testWidgets(
      'Lỗi 4: Tăng refreshTrigger khi chuyển lại tab Tin của tôi tự cập nhật lượt xem mới từ backend',
      (tester) async {
        final now = DateTime(2027, 1, 2, 10);
        final repo = _ServerSideViewIncrementRepository(
          listing: Listing(
            id: 'auto_refresh_item',
            postType: ListingPostType.sell,
            title: 'Đèn bàn học',
            categoryId: 'household',
            price: 0,
            condition: ListingCondition.good,
            description: 'Tặng lại cho bạn sinh viên.',
            imageUrls: const ['local://test/cover.png'],
            ownerId: 'owner_a',
            ownerName: 'Chủ tin A',
            saleStatus: ListingSaleStatus.active,
            viewCount: 1,
            createdAt: now,
            updatedAt: now,
          ),
        );

        Future<void> pumpWithTick(int tick) async {
          await tester.pumpWidget(
            MaterialApp(
              home: CurrentUser(
                id: 'owner_a',
                child: Scaffold(
                  body: MyListingsScreen(
                    repository: repo,
                    refreshTrigger: tick,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await pumpWithTick(0);
        expect(find.text('1 lượt xem'), findsOneWidget);

        // Giả lập có tài khoản khác xem tin trên máy khác (không có notifyListeners cục bộ).
        repo.serverViewCount = 3;

        // Chuyển sang lại tab Tin của tôi -> StudentShell tăng refreshTrigger -> tự cập nhật số lượt xem.
        await pumpWithTick(1);
        expect(find.text('3 lượt xem'), findsOneWidget);
      },
    );
  });
}

class _ZeroViewOnUpdateListingRepository extends InMemoryListingRepository {
  _ZeroViewOnUpdateListingRepository({
    super.initialListings,
    super.currentOwnerProvider,
  });

  @override
  Future<Listing> updateSaleStatus({
    required String listingId,
    required ListingSaleStatus saleStatus,
  }) async {
    final updated = await super.updateSaleStatus(
      listingId: listingId,
      saleStatus: saleStatus,
    );
    // Mô phỏng bản ghi trả về từ PATCH public.listings chưa kèm view_count.
    return updated.copyWith(viewCount: 0);
  }
}

class _ServerSideViewIncrementRepository extends InMemoryListingRepository {
  _ServerSideViewIncrementRepository({required Listing listing})
    : serverViewCount = listing.viewCount,
      super(
        initialListings: [listing],
        currentOwnerProvider: () =>
            ListingOwner(id: listing.ownerId, displayName: listing.ownerName),
      );

  int serverViewCount;

  @override
  Future<List<Listing>> getListingsByOwner(
    String ownerId, {
    bool includeRemoved = false,
  }) async {
    final items = await super.getListingsByOwner(
      ownerId,
      includeRemoved: includeRemoved,
    );
    return [for (final item in items) item.copyWith(viewCount: serverViewCount)];
  }
}
