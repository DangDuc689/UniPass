import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/app/profile_gate.dart';
import 'package:unipass/app/student_shell.dart';
import 'package:unipass/features/auth/auth_service.dart';
import 'package:unipass/features/explore/data/listing_explore_repository.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';
import 'package:unipass/features/listings/listings.dart';

final Uint8List _kPngBytes = Uint8List.fromList(const [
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

class _FakeAuthService implements AuthService {
  _FakeAuthService(this.session);

  @override
  final Session session;

  @override
  Stream<AuthState> get changes => const Stream<AuthState>.empty();

  @override
  Future<Map<String, dynamic>?> readAccess(String userId) async {
    return {'role': 'student', 'is_locked': false};
  }

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async => true;
}

class _FakeGalleryPicker implements ListingGalleryPicker {
  @override
  Future<List<PickedListingImage>> pickImagesFromGallery() async {
    return [PickedListingImage(name: 'anh_test.png', bytes: _kPngBytes)];
  }
}

class _InstantUploader implements ListingImageUploader {
  @override
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  }) async {
    final key = 'local://test/$sourceName';
    ListingLocalImageCache.put(key, bytes);
    return key;
  }
}

class _QueryRecordingRepository extends InMemoryListingRepository {
  final queries = <ListingListQuery>[];

  @override
  Future<List<Listing>> getPublicListings({
    ListingListQuery query = const ListingListQuery(),
  }) {
    queries.add(query);
    return super.getPublicListings(query: query);
  }
}

void main() {
  test('Adapter truyền danh mục và loại tin xuống truy vấn, giữ nguyên null, '
      'từ khóa vẫn lọc ở máy', () async {
    final listingRepo = _QueryRecordingRepository();
    final exploreRepo = ListingExploreRepository(listingRepo);

    await exploreRepo.getPublicListings();
    for (final type in ExplorePostType.values) {
      await exploreRepo.getPublicListings(
        filter: ExploreFilter(
          query: 'giai tich',
          categoryId: 'textbooks',
          postType: type,
        ),
      );
    }

    expect(
      [for (final q in listingRepo.queries) (q.categoryId, q.postType)],
      [
        (null, null),
        ('textbooks', ListingPostType.sell),
        ('textbooks', ListingPostType.buy),
      ],
    );
    expect(listingRepo.queries.map((q) => q.searchQuery), everyElement(isNull));
  });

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

  testWidgets(
    'Khám phá tách 2 tab Đang bán và Tìm mua, và ẩn nút Nhắn tin khi xem tin của chính mình',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime(2026, 12, 29, 9);
      final listingRepo = InMemoryListingRepository(
        initialListings: [
          Listing(
            id: 'sell_mine',
            postType: ListingPostType.sell,
            title: 'Đèn bàn của tôi',
            categoryId: 'household',
            price: 120000,
            condition: ListingCondition.likeNew,
            description: 'Đèn còn rất mới, dùng kỹ.',
            imageUrls: const ['mock://unipass/lamp.jpg'],
            ownerId: 'user_a',
            ownerName: 'Sinh viên A',
            saleStatus: ListingSaleStatus.active,
            createdAt: now,
            updatedAt: now,
          ),
          Listing(
            id: 'sell_other',
            postType: ListingPostType.sell,
            title: 'Máy tính của B',
            categoryId: 'study_supplies',
            price: 400000,
            condition: ListingCondition.good,
            description: 'Máy tính chính hãng hoạt động tốt.',
            imageUrls: const ['mock://unipass/calc.jpg'],
            ownerId: 'user_b',
            ownerName: 'Sinh viên B',
            saleStatus: ListingSaleStatus.active,
            createdAt: now.subtract(const Duration(minutes: 5)),
            updatedAt: now.subtract(const Duration(minutes: 5)),
          ),
          Listing(
            id: 'buy_other',
            postType: ListingPostType.buy,
            title: 'Cần tìm mua giáo trình Vật lý',
            categoryId: 'textbooks',
            price: 70000,
            condition: ListingCondition.good,
            description: 'Mình cần tìm gấp giáo trình Vật lý đại cương.',
            imageUrls: const ['mock://unipass/physics.jpg'],
            ownerId: 'user_b',
            ownerName: 'Sinh viên B',
            saleStatus: ListingSaleStatus.active,
            createdAt: now.subtract(const Duration(minutes: 10)),
            updatedAt: now.subtract(const Duration(minutes: 10)),
          ),
        ],
      );
      final exploreRepo = ListingExploreRepository(listingRepo);
      ExploreChatTarget? chatTarget;

      await tester.pumpWidget(
        MaterialApp(
          home: CurrentUser(
            id: 'user_a',
            child: Scaffold(
              body: ExploreScreen(
                repository: exploreRepo,
                onOpenChat: (_, target) => chatTarget = target,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tab Đang bán chỉ hiện tin bán, không trộn tin Tìm mua.
      expect(find.text('Đèn bàn của tôi'), findsOneWidget);
      expect(find.text('Máy tính của B'), findsOneWidget);
      expect(find.text('Cần tìm mua giáo trình Vật lý'), findsNothing);

      // Mở tin của chính mình -> không hiện nút Nhắn tin, hiện thông báo tin của bạn.
      await tester.tap(find.text('Đèn bàn của tôi'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_message_button')), findsNothing);
      expect(
        find.byKey(const Key('detail_own_listing_notice')),
        findsOneWidget,
      );
      expect(find.text('Đây là tin do bạn đăng'), findsOneWidget);

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();

      // Mở tin của người khác -> vẫn hiện và bấm được nút Nhắn tin.
      await tester.tap(find.text('Máy tính của B'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_message_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('detail_message_button')));
      await tester.pump();
      expect(chatTarget?.listingId, 'sell_other');
      expect(chatTarget?.sellerId, 'user_b');

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();

      // Chuyển sang tab Tìm mua -> chỉ hiện tin Tìm mua, không trộn tin Đang bán.
      await tester.tap(find.byKey(const Key('explore_tab_buy')));
      await tester.pumpAndSettle();
      expect(find.text('Cần tìm mua giáo trình Vật lý'), findsOneWidget);
      expect(find.text('Đèn bàn của tôi'), findsNothing);
      expect(find.text('Máy tính của B'), findsNothing);

      // Mở chi tiết tin Tìm mua -> badge hiển thị "Tìm mua".
      await tester.tap(find.text('Cần tìm mua giáo trình Vật lý'));
      await tester.pumpAndSettle();
      expect(find.text('Tìm mua'), findsOneWidget);
      expect(find.byKey(const Key('detail_message_button')), findsOneWidget);
    },
  );

  testWidgets(
    'Mở thư viện ảnh trong Đăng tin (pause/resume) rồi thoát hoặc lưu vẫn ở tab Tin của tôi và hiện thông báo',
    (tester) async {
      final session = Session(
        accessToken: 'token',
        tokenType: 'bearer',
        user: const User(
          id: 'user_a',
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '',
        ),
      );
      final auth = _FakeAuthService(session);
      final listingRepo = InMemoryListingRepository(
        initialListings: const [],
        currentOwnerProvider: () =>
            const ListingOwner(id: 'user_a', displayName: 'Sinh viên A'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileGate(
            auth: auth,
            session: session,
            onSignOut: () {},
            adminBuilder: (_) => const SizedBox.shrink(),
            student: CurrentUser(id: 'user_a', child: const StudentShell()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Chuyển sang tab Tin của tôi.
      await tester.tap(find.text('Tin của tôi'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn chưa đăng tin nào'), findsOneWidget);

      // 2. Mở màn Đăng tin rồi mô phỏng app bị pause -> resume (giống lúc mở thư viện ảnh).
      final context = tester.element(find.byType(StudentShell));
      unawaited(
        Navigator.of(context).push<Listing>(
          MaterialPageRoute<Listing>(
            builder: (_) => ListingFormScreen(
              mode: ListingFormMode.create,
              repository: listingRepo,
              galleryPicker: _FakeGalleryPicker(),
              imageUploader: _InstantUploader(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // 3. Bấm quay lại -> phải trở về đúng tab Tin của tôi (không nhảy sang Khám phá).
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Bạn chưa đăng tin nào'), findsOneWidget);

      // 4. Mở lại Đăng tin, mô phỏng pause/resume sau khi chọn ảnh rồi lưu tin -> vẫn hiện SnackBar xác nhận & về Tin của tôi.
      final remountedContext = tester.element(find.byType(StudentShell));
      unawaited(
        Navigator.of(remountedContext).push<Listing>(
          MaterialPageRoute<Listing>(
            builder: (_) => ListingFormScreen(
              mode: ListingFormMode.create,
              repository: listingRepo,
              galleryPicker: _FakeGalleryPicker(),
              imageUploader: _InstantUploader(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Thêm ảnh'));
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Sách Giải tích sau pause');
      await tester.enterText(fields.at(1), '80000');
      await tester.enterText(
        fields.at(2),
        'Sách còn rất mới, xem hàng tại thư viện trường.',
      );

      await tester.tap(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.text('Đăng tin'),
        ),
      );
      await tester.pumpAndSettle();

      // Vẫn ở tab Tin của tôi và hiện đúng SnackBar xác nhận!
      expect(find.text('Bạn chưa đăng tin nào'), findsOneWidget);
      expect(
        find.text('Đã đăng tin "Sách Giải tích sau pause".'),
        findsOneWidget,
      );
    },
  );
}
