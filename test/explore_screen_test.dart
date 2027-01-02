import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/listing_card.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';

class _ControlledExploreRepository implements ExploreRepository {
  _ControlledExploreRepository({
    required this.onGetListings,
    List<ExploreCategory>? categories,
    this.onGetById,
  }) : _categories =
           categories ??
           kSampleExploreCategories.where((c) => !c.isHidden).toList();

  final Future<List<ExploreListing>> Function(ExploreFilter filter)
  onGetListings;
  final Future<ExploreListing?> Function(String listingId)? onGetById;
  final List<ExploreCategory> _categories;

  @override
  Future<List<ExploreCategory>> getActiveCategories() async => _categories;

  @override
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  }) {
    return onGetListings(filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    if (onGetById != null) return onGetById!(listingId);
    final items = await onGetListings(const ExploreFilter());
    for (final item in items) {
      if (item.id == listingId) return item;
    }
    return null;
  }

  @override
  Future<int?> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    return null;
  }
}

void main() {
  final fixedNow = DateTime(2026, 12, 23, 12, 0);

  testWidgets('Khám phá hiển thị hai cột tin với ảnh và giá tiền Việt', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExploreScreen(
            repository: InMemoryExploreRepository(referenceTime: fixedNow),
            nowProvider: () => fixedNow,
          ),
        ),
      ),
    );

    final cards = find.byType(ListingCard);
    expect(cards, findsNWidgets(6));
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.text('85.000 đ'), findsOneWidget);
    expect(find.text('ĐH Bách khoa · 5 phút'), findsOneWidget);

    // Tin đã bán, bị ẩn và đã gỡ không được xuất hiện.
    expect(find.text('Giáo trình Cấu trúc dữ liệu'), findsNothing);
    expect(find.text('Vé sự kiện sinh viên'), findsNothing);
    expect(find.text('Tai nghe cũ hỏng mic'), findsNothing);

    final first = tester.getRect(cards.first);
    final second = tester.getRect(cards.at(1));
    final third = tester.getRect(cards.at(2));
    expect(second.top, first.top);
    expect(second.left, greaterThan(first.right));
    expect(third.left, first.left);
    expect(third.top, greaterThan(first.bottom));
  });

  testWidgets('Cỡ chữ lớn chuyển sang một cột và cuộn được đến tin cuối', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExploreScreen())),
    );

    final cards = find.byType(ListingCard);
    expect(
      tester.getTopLeft(cards.at(1)).dy,
      greaterThan(tester.getBottomLeft(cards.first).dy),
    );
    final lastTitle = find.text('Bài tập Giải tích nâng cao');
    await tester.scrollUntilVisible(
      lastTitle,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(lastTitle.hitTestable(), findsOneWidget);
  });

  testWidgets('Khám phá giữ trạng thái trống khi không có tin', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExploreScreen(
            repository: InMemoryExploreRepository(initialListings: const []),
          ),
        ),
      ),
    );
    expect(find.text('Chưa có tin bán'), findsOneWidget);
    expect(find.byType(ListingCard), findsNothing);
  });

  testWidgets('Hiển thị trạng thái đang tải, tải lỗi và thử lại thành công', (
    tester,
  ) async {
    final completer = Completer<List<ExploreListing>>();
    var attempt = 0;
    final repo = _ControlledExploreRepository(
      onGetListings: (_) {
        attempt++;
        if (attempt == 1) return completer.future;
        return Future.value(
          createSampleExploreListings(referenceTime: fixedNow),
        );
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ExploreScreen(repository: repo)),
      ),
    );

    // Đang chờ tải ban đầu.
    expect(find.bySemanticsLabel('Đang tải danh sách tin bán'), findsOneWidget);

    // Giả lập tải thất bại.
    completer.completeError(Exception('Mất kết nối'));
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách tin'), findsOneWidget);
    expect(find.byKey(const Key('explore_retry_button')), findsOneWidget);

    // Nhấn Thử lại -> tải thành công.
    await tester.tap(find.byKey(const Key('explore_retry_button')));
    await tester.pumpAndSettle();
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.byType(ListingCard), findsNWidgets(6));
  });

  testWidgets('Lọc ngay theo tiêu đề, bỏ qua hoa thường và dấu tiếng Việt', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExploreScreen())),
    );
    final search = find.byType(TextField);

    await tester.enterText(search, '  GIAI   tich 1 ');
    await tester.pump();
    expect(find.text('1 kết quả'), findsOneWidget);
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.byType(ListingCard), findsOneWidget);

    await tester.enterText(search, 'ba');
    await tester.pump();
    expect(find.text('3 kết quả'), findsOneWidget);
    expect(find.text('Đèn bàn học'), findsOneWidget);
    expect(find.text('Balo vải canvas'), findsOneWidget);
    expect(find.text('Bài tập Giải tích nâng cao'), findsOneWidget);

    for (final query in ['den ban', 'ĐÈN', 'Đe\u0300n']) {
      await tester.enterText(search, query);
      await tester.pump();
      expect(find.byType(ListingCard), findsOneWidget);
      expect(find.text('Đèn bàn học'), findsOneWidget);
    }
  });

  testWidgets('Không tìm theo tên trường và xóa từ khóa để xem lại mọi tin', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExploreScreen())),
    );
    final search = find.byType(TextField);
    final clear = find.byTooltip('Xóa từ khóa');
    expect(clear, findsNothing);

    await tester.enterText(search, 'Bách khoa');
    await tester.pump();
    expect(find.text('Không tìm thấy tin'), findsOneWidget);
    expect(find.byType(ListingCard), findsNothing);

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(clear, findsNothing);
    expect(find.text('Đang bán'), findsOneWidget);
    expect(find.byType(ListingCard), findsNWidgets(6));
  });

  testWidgets('Xóa được từ khóa khi xoay ngang, chữ lớn và bàn phím đang mở', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 360);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(), body: const ExploreScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'den ban');
    tester.view.viewInsets = const FakeViewPadding(bottom: 232);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa từ khóa'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Xóa từ khóa'), findsNothing);
  });

  testWidgets(
    'Bộ lọc kiểm tra khoảng giá hợp lệ, kết hợp AND từ khóa + danh mục + giá và xóa bộ lọc khôi phục danh sách',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(
              repository: InMemoryExploreRepository(referenceTime: fixedNow),
              nowProvider: () => fixedNow,
            ),
          ),
        ),
      );

      // Nhập từ khóa "Giải tích" (khớp 3 giáo trình: 60k, 85k, 195k).
      await tester.enterText(find.byType(TextField), 'Giải tích');
      await tester.pump();
      expect(find.text('3 kết quả'), findsOneWidget);

      // Mở BottomSheet Bộ lọc.
      await tester.tap(find.byKey(const Key('explore_filter_button')));
      await tester.pumpAndSettle();

      // Danh mục ẩn "Thời trang" không xuất hiện trong Bộ lọc.
      expect(find.text('Thời trang'), findsNothing);

      // Chọn danh mục "Giáo trình" trong sheet.
      await tester.tap(find.text('Giáo trình').last);
      await tester.pump();

      // Kiểm tra nhập giá âm -> báo lỗi và khóa nút áp dụng.
      await tester.enterText(
        find.byKey(const Key('filter_min_price_field')),
        '-10000',
      );
      await tester.pump();
      expect(find.text('Giá không được âm.'), findsOneWidget);
      final applyButtonAfterNegative = tester.widget<FilledButton>(
        find.byKey(const Key('filter_apply_button')),
      );
      expect(applyButtonAfterNegative.onPressed, isNull);

      // Kiểm tra giá tối thiểu > giá tối đa -> báo lỗi.
      await tester.enterText(
        find.byKey(const Key('filter_min_price_field')),
        '200.000',
      );
      await tester.enterText(
        find.byKey(const Key('filter_max_price_field')),
        '100.000',
      );
      await tester.pump();
      expect(
        find.text('Giá tối thiểu không được lớn hơn giá tối đa.'),
        findsOneWidget,
      );

      // Nhập khoảng giá hợp lệ 70.000 - 150.000 -> chỉ khớp "Giáo trình Giải tích 1" (85.000 đ).
      await tester.enterText(
        find.byKey(const Key('filter_min_price_field')),
        '70.000',
      );
      await tester.enterText(
        find.byKey(const Key('filter_max_price_field')),
        '150.000',
      );
      await tester.pump();
      expect(find.text('Xem 1 kết quả'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filter_apply_button')));
      await tester.pumpAndSettle();

      // Kiểm tra kết quả, chip bộ lọc đang áp dụng và chấm báo lọc.
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
      expect(find.text('Giáo trình Giải tích 2'), findsNothing);
      expect(find.text('Bài tập Giải tích nâng cao'), findsNothing);
      expect(find.byTooltip('Xóa lọc danh mục'), findsNothing);
      expect(find.text('70.000 – 150.000 đ'), findsOneWidget);
      expect(
        find.byKey(const Key('explore_filter_active_dot')),
        findsOneWidget,
      );

      // Bấm Xóa bộ lọc -> khôi phục đủ 3 kết quả của từ khóa "Giải tích".
      await tester.tap(find.byKey(const Key('explore_clear_filters_button')));
      await tester.pumpAndSettle();
      expect(find.text('3 kết quả'), findsOneWidget);
      expect(find.byKey(const Key('explore_filter_active_dot')), findsNothing);
    },
  );

  testWidgets(
    'Giữ cố định hàng ô danh mục khi lọc, chọn lại hoặc bấm Tất cả để bỏ lọc và chỉ hiện chip phụ khi lọc giá',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(
              repository: InMemoryExploreRepository(referenceTime: fixedNow),
              nowProvider: () => fixedNow,
            ),
          ),
        ),
      );

      final allTile = find.byKey(const Key('explore_category_all'));
      final textbooksTile = find.byKey(
        const ValueKey('explore_category_textbooks'),
      );
      final electronicsTile = find.byKey(
        const ValueKey('explore_category_electronics'),
      );

      expect(allTile, findsOneWidget);
      expect(textbooksTile, findsOneWidget);
      expect(electronicsTile, findsOneWidget);
      expect(
        find.byKey(const Key('explore_clear_filters_button')),
        findsNothing,
      );

      // Chọn Giáo trình -> giữ nguyên hàng ô danh mục, không hiện thanh chip phụ.
      await tester.tap(textbooksTile);
      await tester.pumpAndSettle();
      expect(allTile, findsOneWidget);
      expect(electronicsTile, findsOneWidget);
      expect(
        find.byKey(const Key('explore_clear_filters_button')),
        findsNothing,
      );
      expect(find.text('3 kết quả'), findsOneWidget);

      // Chuyển thẳng sang Đồ điện tử mà không cần xóa bộ lọc trước.
      await tester.tap(electronicsTile);
      await tester.pumpAndSettle();
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Tai nghe Sony'), findsOneWidget);

      // Bấm lại vào chính ô Đồ điện tử -> tự bỏ lọc về Tất cả.
      await tester.tap(electronicsTile);
      await tester.pumpAndSettle();
      expect(find.text('Đang bán'), findsOneWidget);
      expect(find.byType(ListingCard), findsNWidgets(6));

      // Chọn lại Giáo trình rồi bấm ô Tất cả -> bỏ lọc về danh sách ban đầu.
      await tester.tap(textbooksTile);
      await tester.pumpAndSettle();
      expect(find.text('3 kết quả'), findsOneWidget);
      await tester.tap(allTile);
      await tester.pumpAndSettle();
      expect(find.text('Đang bán'), findsOneWidget);
      expect(find.byType(ListingCard), findsNWidgets(6));
    },
  );

  testWidgets('Sắp xếp đúng theo giá thấp đến cao, cao đến thấp và mới nhất', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExploreScreen(
            repository: InMemoryExploreRepository(referenceTime: fixedNow),
            nowProvider: () => fixedNow,
          ),
        ),
      ),
    );

    List<String> currentTitles() {
      return tester
          .widgetList<ListingCard>(find.byType(ListingCard))
          .map((card) => card.listing.title)
          .toList();
    }

    // Mặc định: Mới nhất.
    expect(currentTitles().first, 'Giáo trình Giải tích 1');
    expect(currentTitles().last, 'Bài tập Giải tích nâng cao');

    // Chuyển sang Giá thấp đến cao.
    await tester.tap(find.byKey(const Key('explore_sort_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giá thấp đến cao'));
    await tester.pumpAndSettle();
    expect(currentTitles().first, 'Bài tập Giải tích nâng cao'); // 60k
    expect(currentTitles().last, 'Tai nghe Sony'); // 450k

    // Chuyển sang Giá cao đến thấp.
    await tester.tap(find.byKey(const Key('explore_sort_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giá cao đến thấp'));
    await tester.pumpAndSettle();
    expect(currentTitles().first, 'Tai nghe Sony'); // 450k
    expect(currentTitles().last, 'Bài tập Giải tích nâng cao'); // 60k
  });

  testWidgets(
    'Mở chi tiết tin đúng sản phẩm, Nhắn tin truyền đúng listingId/sellerId và giữ bộ lọc khi quay lại',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      ExploreChatTarget? capturedChatTarget;
      final repo = InMemoryExploreRepository(referenceTime: fixedNow);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(
              repository: repo,
              nowProvider: () => fixedNow,
              onOpenChat: (_, target) => capturedChatTarget = target,
            ),
          ),
        ),
      );

      // Thiết lập từ khóa + chọn nhanh danh mục Giáo trình + sắp xếp giá thấp đến cao.
      await tester.enterText(find.byType(TextField), 'Giải tích');
      await tester.pump();
      await tester.tap(find.text('Giáo trình').first);
      await tester.pump();
      await tester.tap(find.byKey(const Key('explore_sort_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giá thấp đến cao'));
      await tester.pumpAndSettle();

      // Mở chi tiết "Giáo trình Giải tích 1".
      await tester.tap(find.text('Giáo trình Giải tích 1'));
      await tester.pumpAndSettle();

      expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
      expect(find.text('85.000 đ'), findsOneWidget);
      expect(find.text('Đang bán'), findsOneWidget);
      expect(find.text('Như mới'), findsOneWidget);
      expect(find.text('Minh Anh'), findsOneWidget);
      expect(find.text('ĐH Bách khoa'), findsOneWidget);
      expect(find.textContaining('Sách còn sạch'), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);

      // Bấm Nhắn tin -> truyền đúng listingId & sellerId sang phần chat Issue #6.
      await tester.tap(find.byKey(const Key('detail_message_button')));
      await tester.pump();
      expect(capturedChatTarget, isNotNull);
      expect(capturedChatTarget!.listingId, 'listing_001');
      expect(capturedChatTarget!.sellerId, 'seller_minh_anh');
      expect(capturedChatTarget!.listingTitle, 'Giáo trình Giải tích 1');
      expect(capturedChatTarget!.sellerName, 'Minh Anh');

      // Quay lại danh sách -> giữ nguyên từ khóa, danh mục và cách sắp xếp.
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Giải tích',
      );
      expect(
        find.byKey(const Key('explore_filter_active_dot')),
        findsOneWidget,
      );
      expect(find.text('Giá thấp đến cao'), findsOneWidget);
    },
  );

  testWidgets(
    'Tin bị đánh dấu đã bán hoặc bị admin ẩn không còn trong danh sách sau khi tải lại và báo đúng ở màn chi tiết',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = InMemoryExploreRepository(referenceTime: fixedNow);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(repository: repo, nowProvider: () => fixedNow),
          ),
        ),
      );

      expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
      expect(find.text('Tai nghe Sony'), findsOneWidget);

      // Người bán đánh dấu Đã bán cho Giải tích 1, Admin ẩn Tai nghe Sony.
      repo.updateSaleStatus('listing_001', ExploreSaleStatus.sold);
      repo.setAdminHidden('listing_002', true);

      // Mở thử Giải tích 1 vừa bị đánh dấu Đã bán -> màn chi tiết báo đã bán, không có nút Nhắn tin.
      await tester.tap(find.text('Giáo trình Giải tích 1'));
      await tester.pumpAndSettle();
      expect(find.text('Món đồ này đã được bán'), findsOneWidget);
      expect(find.byKey(const Key('detail_message_button')), findsNothing);

      // Bấm Quay lại danh sách -> danh sách đồng bộ lại, cả 2 tin đã bán và bị ẩn đều biến mất.
      await tester.tap(find.text('Quay lại danh sách'));
      await tester.pumpAndSettle();
      expect(find.text('Giáo trình Giải tích 1'), findsNothing);
      expect(find.text('Tai nghe Sony'), findsNothing);
      expect(find.byType(ListingCard), findsNWidgets(4));
    },
  );

  testWidgets(
    'Chi tiết tin phân biệt rõ tin bị ẩn do kiểm duyệt và tin đã gỡ',
    (tester) async {
      final repo = InMemoryExploreRepository(referenceTime: fixedNow);

      // 1. Tin bị admin ẩn (listing_008: saleStatus=active, isHiddenByAdmin=true).
      await tester.pumpWidget(
        MaterialApp(
          home: ListingDetailScreen(
            listingId: 'listing_008',
            repository: repo,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tin đã bị ẩn do kiểm duyệt'), findsOneWidget);
      expect(find.byKey(const Key('detail_message_button')), findsNothing);
      expect(find.text('Quay lại danh sách'), findsOneWidget);

      // 2. Tin đã gỡ (listing_009: saleStatus=removed).
      await tester.pumpWidget(
        MaterialApp(
          home: ListingDetailScreen(
            listingId: 'listing_009',
            repository: repo,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tin này không còn hiển thị'), findsOneWidget);
      expect(find.byKey(const Key('detail_message_button')), findsNothing);
    },
  );

  testWidgets('Chi tiết tin xử lý tải lỗi, thử lại và xem nhiều ảnh', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var attempts = 0;
    final multiImageListing = ExploreListing(
      id: 'listing_multi',
      title: 'Bộ giáo trình Giải tích',
      categoryId: 'textbooks',
      price: 110000,
      condition: ExploreListingCondition.likeNew,
      description: 'Gồm 2 cuốn sạch đẹp.',
      imageUrls: const [
        'assets/explore/calculus.jpg',
        'assets/explore/desk_lamp.jpg',
      ],
      sellerId: 'seller_minh_anh',
      sellerName: 'Minh Anh',
      sellerSchool: 'ĐH Bách khoa',
      createdAt: fixedNow.subtract(const Duration(minutes: 10)),
    );

    final repo = _ControlledExploreRepository(
      onGetListings: (_) async => [multiImageListing],
      onGetById: (_) async {
        attempts++;
        if (attempts == 1) throw Exception('Lỗi mạng');
        return multiImageListing;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ListingDetailScreen(
          listingId: 'listing_multi',
          repository: repo,
          nowProvider: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Không thể tải bài đăng'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('Bộ giáo trình Giải tích'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
  });
}
