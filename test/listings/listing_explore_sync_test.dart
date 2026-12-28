import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/data/listing_explore_repository.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/listings/listings.dart';

void main() {
  testWidgets(
    'ExploreScreen tự đồng bộ khi chủ tin đăng mới, đổi trạng thái bán hoặc tin bị Admin ẩn',
    (tester) async {
      final listingRepo = InMemoryListingRepository(
        initialListings: const [],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      );
      final exploreRepo = ListingExploreRepository(listingRepo);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ExploreScreen(repository: exploreRepo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa có tin bán'), findsOneWidget);

      // 1. Chủ tin đăng tin mới -> Khám phá tự hiện ngay.
      final created = await listingRepo.createListing(
        const CreateListingInput(
          postType: ListingPostType.sell,
          title: 'Giáo trình Giải tích mới đăng',
          categoryId: 'textbooks',
          price: 95000,
          condition: ListingCondition.likeNew,
          description: 'Sách sạch đẹp, xem tại thư viện trường.',
          imageUrls: ['mock://unipass/new.jpg'],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Giáo trình Giải tích mới đăng'), findsOneWidget);

      // 2. Chủ tin chuyển sang Đã giữ chỗ rồi Đã bán -> biến mất khỏi Khám phá.
      await listingRepo.updateSaleStatus(
        listingId: created.id,
        saleStatus: ListingSaleStatus.reserved,
      );
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Giải tích mới đăng'), findsNothing);

      await listingRepo.updateSaleStatus(
        listingId: created.id,
        saleStatus: ListingSaleStatus.sold,
      );
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Giải tích mới đăng'), findsNothing);

      // 3. Admin ẩn tin -> chủ tin đổi lại sang Đang bán -> vẫn không hiện công khai.
      await listingRepo.setAdminHidden(listingId: created.id, isHidden: true);
      await listingRepo.updateSaleStatus(
        listingId: created.id,
        saleStatus: ListingSaleStatus.active,
      );
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Giải tích mới đăng'), findsNothing);
    },
  );
}
