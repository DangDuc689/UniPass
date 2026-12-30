import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/features/listings/listings.dart';

// Ảnh PNG 1x1 hợp lệ dùng để kiểm tra hiển thị ảnh thật trên thẻ tin.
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

Listing _makeListing({
  required String id,
  required String ownerId,
  required String title,
  int price = 85000,
  ListingSaleStatus saleStatus = ListingSaleStatus.active,
  bool isHiddenByAdmin = false,
  String imageUrl = 'local://test/sample_cover.png',
}) {
  final now = DateTime(2026, 12, 27, 10);
  return Listing(
    id: id,
    postType: ListingPostType.sell,
    title: title,
    categoryId: 'textbooks',
    price: price,
    condition: ListingCondition.likeNew,
    description: 'Sách sạch đẹp, hẹn xem hàng trực tiếp tại thư viện trường.',
    imageUrls: [imageUrl],
    ownerId: ownerId,
    ownerName: 'Sinh viên $ownerId',
    saleStatus: saleStatus,
    isHiddenByAdmin: isHiddenByAdmin,
    createdAt: now,
    updatedAt: now,
  );
}

class _FailingStatusRepository extends InMemoryListingRepository {
  _FailingStatusRepository({super.initialListings, super.currentOwnerProvider});

  bool shouldFailStatusUpdate = false;
  bool shouldFailInitialLoad = false;

  @override
  Future<List<Listing>> getListingsByOwner(
    String ownerId, {
    bool includeRemoved = false,
  }) async {
    if (shouldFailInitialLoad) {
      throw const ListingException('Mất kết nối máy chủ.');
    }
    return super.getListingsByOwner(ownerId, includeRemoved: includeRemoved);
  }

  @override
  Future<Listing> updateSaleStatus({
    required String listingId,
    required ListingSaleStatus saleStatus,
  }) async {
    if (shouldFailStatusUpdate) {
      throw const ListingException('Không thể lưu trạng thái do lỗi mạng.');
    }
    return super.updateSaleStatus(listingId: listingId, saleStatus: saleStatus);
  }
}

class _FakeGalleryPicker implements ListingGalleryPicker {
  @override
  Future<List<PickedListingImage>> pickImagesFromGallery() async {
    return [PickedListingImage(name: 'sach_moi.png', bytes: _kSamplePngBytes)];
  }
}

class _InstantImageUploader implements ListingImageUploader {
  @override
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  }) async {
    final key = 'local://test/uploaded_$sourceName';
    ListingLocalImageCache.put(key, bytes);
    return key;
  }
}

Widget _wrapScreen({
  required String userId,
  required ListingRepository repository,
  ListingGalleryPicker? galleryPicker,
  ListingImageUploader? imageUploader,
}) {
  return MaterialApp(
    home: CurrentUser(
      id: userId,
      child: Scaffold(
        body: MyListingsScreen(
          repository: repository,
          galleryPicker: galleryPicker,
          imageUploader: imageUploader,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    ListingLocalImageCache.put(
      'local://test/sample_cover.png',
      _kSamplePngBytes,
    );
  });

  testWidgets('Hai tài khoản có tin riêng, mỗi người chỉ thấy tin của mình', (
    tester,
  ) async {
    final repo = InMemoryListingRepository(
      initialListings: [
        _makeListing(
          id: 'item_a',
          ownerId: 'user_a',
          title: 'Giáo trình Giải tích của A',
          price: 85000,
        ),
        _makeListing(
          id: 'item_b',
          ownerId: 'user_b',
          title: 'Máy tính Casio của B',
          price: 420000,
        ),
      ],
      currentOwnerProvider: () =>
          const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
    );

    await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
    await tester.pumpAndSettle();

    expect(find.text('Giáo trình Giải tích của A'), findsOneWidget);
    expect(find.text('85.000 đ'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Máy tính Casio của B'), findsNothing);

    await tester.pumpWidget(_wrapScreen(userId: 'user_b', repository: repo));
    await tester.pumpAndSettle();

    expect(find.text('Máy tính Casio của B'), findsOneWidget);
    expect(find.text('420.000 đ'), findsOneWidget);
    expect(find.text('Giáo trình Giải tích của A'), findsNothing);
  });

  testWidgets(
    'Chuyển Đang bán -> Đã giữ chỗ -> Đã bán, giữ trạng thái khi mở lại và loại khỏi tin đang bán',
    (tester) async {
      final repo = InMemoryListingRepository(
        initialListings: [
          _makeListing(
            id: 'item_1',
            ownerId: 'user_a',
            title: 'Đèn bàn học chống cận',
            price: 130000,
            saleStatus: ListingSaleStatus.active,
          ),
        ],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      );

      await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
      await tester.pumpAndSettle();

      expect((await repo.getPublicListings()).map((e) => e.id), ['item_1']);

      await tester.tap(
        find.byKey(const ValueKey('listing_status_item_1_reserved')),
      );
      await tester.pumpAndSettle();

      final reservedBadge = find.descendant(
        of: find.byKey(const ValueKey('listing_status_badge_item_1')),
        matching: find.text('Đã giữ chỗ'),
      );
      expect(reservedBadge, findsOneWidget);
      expect(await repo.getPublicListings(), isEmpty);

      await tester.tap(
        find.byKey(const ValueKey('listing_status_item_1_sold')),
      );
      await tester.pumpAndSettle();

      final soldBadge = find.descendant(
        of: find.byKey(const ValueKey('listing_status_badge_item_1')),
        matching: find.text('Đã bán'),
      );
      expect(soldBadge, findsOneWidget);
      expect(await repo.getPublicListings(), isEmpty);

      // Giả lập mở lại ứng dụng trên cùng nguồn dữ liệu.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
      await tester.pumpAndSettle();

      expect(soldBadge, findsOneWidget);
    },
  );

  testWidgets(
    'Báo lỗi và giữ nguyên trạng thái cũ khi lưu trạng thái thất bại',
    (tester) async {
      final repo = _FailingStatusRepository(
        initialListings: [
          _makeListing(
            id: 'item_err',
            ownerId: 'user_a',
            title: 'Balo laptop sinh viên',
            saleStatus: ListingSaleStatus.active,
          ),
        ],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      )..shouldFailStatusUpdate = true;

      await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('listing_status_item_err_reserved')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Không thể lưu trạng thái do lỗi mạng.'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('listing_status_badge_item_err')),
          matching: find.text('Đang bán'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Đổi trạng thái bán của tin bị Admin ẩn vẫn giữ cờ ẩn và không hiện lại công khai',
    (tester) async {
      final repo = InMemoryListingRepository(
        initialListings: [
          _makeListing(
            id: 'item_hidden',
            ownerId: 'user_a',
            title: 'Tin đang bị Admin ẩn',
            saleStatus: ListingSaleStatus.active,
            isHiddenByAdmin: true,
          ),
        ],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      );

      await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Bị ẩn do kiểm duyệt'), findsOneWidget);
      expect(await repo.getPublicListings(), isEmpty);

      await tester.tap(
        find.byKey(const ValueKey('listing_status_item_hidden_reserved')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('listing_status_item_hidden_active')),
      );
      await tester.pumpAndSettle();

      final owned = await repo.getListingsByOwner('user_a');
      expect(owned.single.saleStatus, ListingSaleStatus.active);
      expect(owned.single.isHiddenByAdmin, isTrue);
      expect(find.text('Bị ẩn do kiểm duyệt'), findsOneWidget);
      expect(await repo.getPublicListings(), isEmpty);
    },
  );

  testWidgets(
    'Dùng lại thao tác tạo, sửa và gỡ có xác nhận từ màn Tin của tôi',
    (tester) async {
      final repo = InMemoryListingRepository(
        initialListings: [
          _makeListing(
            id: 'item_edit',
            ownerId: 'user_a',
            title: 'Giáo trình Cũ',
            price: 60000,
            saleStatus: ListingSaleStatus.reserved,
            isHiddenByAdmin: true,
          ),
        ],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      );

      await tester.pumpWidget(
        _wrapScreen(
          userId: 'user_a',
          repository: repo,
          galleryPicker: _FakeGalleryPicker(),
          imageUploader: _InstantImageUploader(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Sửa tin -> giữ nguyên trạng thái bán và cờ ẩn.
      await tester.tap(find.byKey(const ValueKey('listing_edit_item_edit')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Giáo trình Đã Sửa');
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      expect(find.text('Giáo trình Đã Sửa'), findsOneWidget);
      final edited = (await repo.getListingsByOwner('user_a')).single;
      expect(edited.saleStatus, ListingSaleStatus.reserved);
      expect(edited.isHiddenByAdmin, isTrue);

      // 2. Gỡ tin: bấm Hủy thì giữ nguyên, bấm Gỡ tin thì gỡ mềm.
      await tester.tap(find.byKey(const ValueKey('listing_remove_item_edit')));
      await tester.pumpAndSettle();
      expect(find.text('Gỡ bài đăng?'), findsOneWidget);

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Đã Sửa'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('listing_remove_item_edit')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Gỡ tin'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bạn chưa đăng tin nào'), findsOneWidget);
      final allIncludingRemoved = await repo.getListingsByOwner(
        'user_a',
        includeRemoved: true,
      );
      expect(allIncludingRemoved.single.saleStatus, ListingSaleStatus.removed);

      // Đợi SnackBar thông báo gỡ tin ẩn đi để không che nút Đăng tin ở cuối màn hình.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Tạo tin mới từ trạng thái trống.
      await tester.tap(find.text('Đăng tin'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Thêm ảnh'));
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'Sách Xác suất thống kê');
      await tester.enterText(textFields.at(1), '75000');
      await tester.enterText(
        textFields.at(2),
        'Sách còn mới, không rách trang nào, giao dịch tại trường.',
      );

      await tester.tap(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.text('Đăng tin'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sách Xác suất thống kê'), findsOneWidget);
      expect(find.text('75.000 đ'), findsOneWidget);
    },
  );

  testWidgets('Hiển thị lỗi tải danh sách và cho phép thử lại thành công', (
    tester,
  ) async {
    final repo = _FailingStatusRepository(
      initialListings: [
        _makeListing(
          id: 'item_retry',
          ownerId: 'user_a',
          title: 'Tai nghe học tiếng Anh',
        ),
      ],
      currentOwnerProvider: () =>
          const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
    )..shouldFailInitialLoad = true;

    await tester.pumpWidget(_wrapScreen(userId: 'user_a', repository: repo));
    await tester.pumpAndSettle();

    expect(find.text('Mất kết nối máy chủ.'), findsOneWidget);
    expect(find.byKey(const Key('my_listings_retry_button')), findsOneWidget);

    repo.shouldFailInitialLoad = false;
    await tester.tap(find.byKey(const Key('my_listings_retry_button')));
    await tester.pumpAndSettle();

    expect(find.text('Tai nghe học tiếng Anh'), findsOneWidget);
  });
}
