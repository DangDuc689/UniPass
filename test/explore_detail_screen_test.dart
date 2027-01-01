import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/data/explore_sample_data.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/listing_card.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/explore/models/explore_models.dart';
import 'package:unipass/features/explore/widgets/listing_detail_top_bar.dart';
import 'package:unipass/features/explore/widgets/similar_listings_section.dart';
import 'package:unipass/features/explore/widgets/similar_listings_skeleton.dart';

/// Dữ liệu mẫu, cho phép chặn hoặc làm lỗi từng lệnh đọc.
class _SpyRepository extends InMemoryExploreRepository {
  _SpyRepository({super.referenceTime, super.initialListings});

  final filters = <ExploreFilter>[];
  Future<List<ExploreListing>> Function(ExploreFilter filter)? onGetListings;
  Future<void> Function(String id)? beforeGetById;

  @override
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  }) {
    filters.add(filter);
    return onGetListings?.call(filter) ??
        super.getPublicListings(filter: filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    await beforeGetById?.call(listingId);
    return super.getListingById(listingId);
  }
}

/// Mô phỏng Android 14+: chữ nhỏ phóng gấp đôi, số lớn giữ nguyên.
class _NonLinearTextScaler extends TextScaler {
  const _NonLinearTextScaler();

  @override
  double scale(double fontSize) => fontSize < 30 ? fontSize * 2 : fontSize;

  @override
  double get textScaleFactor => 2;
}

void main() {
  final now = DateTime(2026, 12, 31, 9);
  final shareButton = find.byKey(const Key('detail_share_button'));
  const expectedLink = 'https://unipass-share.pages.dev/listing/listing_001';

  Future<void> openShare(WidgetTester tester) async {
    await tester.tap(shareButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
  }

  Future<void> shareViaApps(WidgetTester tester) async {
    await openShare(tester);
    await tester.tap(find.text('Ứng dụng khác'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
  }

  final messageButton = find.byKey(const Key('detail_message_button'));
  final sectionTitle = find.text('Tin tương tự');
  final skeleton = find.byType(SimilarListingsSkeleton);
  final retryButton = find.byKey(const Key('detail_similar_retry'));

  Widget detailApp(
    ExploreRepository repository,
    String listingId, {
    ExploreListing? initialListing,
    String? currentUserId,
    ExploreChatLauncher? onOpenChat,
    ListingShareLauncher? onShare,
  }) => MaterialApp(
    home: ListingDetailScreen(
      listingId: listingId,
      repository: repository,
      initialListing: initialListing,
      currentUserId: currentUserId,
      onOpenChat: onOpenChat,
      onShare: onShare ?? (_, _) async {},
      nowProvider: () => now,
    ),
  );

  Future<void> usePhone(
    WidgetTester tester, [
    Size size = const Size(390, 844),
  ]) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  /// Đẩy vài khung hình khi còn hiệu ứng lặp, lúc pumpAndSettle không dừng được.
  Future<void> pumpLoading(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  List<String> similarIds(WidgetTester tester) => [
    for (final card in tester.widgetList<ListingCard>(find.byType(ListingCard)))
      card.listing.id,
  ];

  Future<void> tapSimilar(WidgetTester tester, String id) async {
    final card = find.byKey(ValueKey('similar_listing_$id'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  testWidgets('Hiện tin tương tự đúng thứ tự dưới người đăng', (tester) async {
    await usePhone(tester);
    final repo = _SpyRepository(referenceTime: now);
    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await tester.pumpAndSettle();

    expect(similarIds(tester), ['listing_005', 'listing_006']);
    expect(
      tester.getTopLeft(sectionTitle).dy,
      greaterThan(tester.getBottomLeft(find.text('Minh Anh')).dy),
    );
    expect(repo.filters, const [
      ExploreFilter(categoryId: 'textbooks', postType: ExplorePostType.sell),
    ]);
  });

  testWidgets('Ẩn cả mục khi không có tin tương tự', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(
      detailApp(_SpyRepository(referenceTime: now), 'listing_002'),
    );
    await tester.pumpAndSettle();

    expect(sectionTitle, findsNothing);
    expect(find.byType(ListingCard), findsNothing);
    expect(messageButton, findsOneWidget);
  });

  testWidgets(
    'Khám phá → A → B → Nhắn tin dùng dữ liệu của B, quay lại đúng A và giữ bộ lọc',
    (tester) async {
      await usePhone(tester);
      ExploreChatTarget? target;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(
              repository: _SpyRepository(referenceTime: now),
              nowProvider: () => now,
              onOpenChat: (_, value) => target = value,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'giai tich 1');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListingCard));
      await tester.pumpAndSettle();

      // Gợi ý không bị giới hạn bởi từ khóa đang lọc ở Khám phá.
      await tapSimilar(tester, 'listing_005');
      expect(find.text('Minh Khôi'), findsOneWidget);
      await tester.tap(messageButton);
      expect(target?.listingId, 'listing_005');
      expect(target?.sellerId, 'seller_minh_khoi');

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Minh Anh', skipOffstage: false), findsOneWidget);
      expect(similarIds(tester), ['listing_005', 'listing_006']);

      // Về đầu trang vì hàng nút cuộn theo ảnh.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'giai tich 1',
      );
      expect(find.text('1 kết quả'), findsOneWidget);
    },
  );

  testWidgets('Mở tin tương tự do mình đăng thì ẩn nút Nhắn tin', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      detailApp(
        _SpyRepository(referenceTime: now),
        'listing_001',
        currentUserId: 'seller_minh_khoi',
      ),
    );
    await tester.pumpAndSettle();
    expect(messageButton, findsOneWidget);

    await tapSimilar(tester, 'listing_005');
    expect(messageButton, findsNothing);
    expect(find.byKey(const Key('detail_own_listing_notice')), findsOneWidget);
    expect(shareButton, findsOneWidget);
  });

  testWidgets('Tin tương tự vừa bị bán hoặc ẩn báo đúng và không cho chia sẻ', (
    tester,
  ) async {
    await usePhone(tester);
    final repo = _SpyRepository(referenceTime: now);
    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await tester.pumpAndSettle();
    repo.updateSaleStatus('listing_005', ExploreSaleStatus.sold);
    repo.setAdminHidden('listing_006', true);

    await tapSimilar(tester, 'listing_005');
    expect(find.text('Món đồ này đã được bán'), findsOneWidget);
    expect(shareButton, findsNothing);
    await tester.tap(find.text('Quay lại danh sách'));
    await tester.pumpAndSettle();

    await tapSimilar(tester, 'listing_006');
    expect(find.text('Tin đã bị ẩn do kiểm duyệt'), findsOneWidget);
    expect(shareButton, findsNothing);
  });

  testWidgets(
    'Tải chậm hiện skeleton, lỗi hiện Thử lại và chỉ tải lại mục gợi ý',
    (tester) async {
      await usePhone(tester);
      final pending = <Completer<List<ExploreListing>>>[];
      var detailReads = 0;
      final repo = _SpyRepository(referenceTime: now)
        ..beforeGetById = ((_) async => detailReads++)
        ..onGetListings = (_) {
          pending.add(Completer());
          return pending.last.future;
        };
      var chats = 0;
      var shares = 0;
      await tester.pumpWidget(
        detailApp(
          repo,
          'listing_001',
          onOpenChat: (_, _) => chats++,
          onShare: (_, _) async => shares++,
        ),
      );
      // Shimmer chạy liên tục nên không dùng pumpAndSettle khi đang tải.
      await pumpLoading(tester);

      Future<void> expectDetailUsable(int times) async {
        expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
        await shareViaApps(tester);
        await tester.tap(messageButton);
        await tester.pump();
        expect((shares, chats), (times, times));
      }

      expect(sectionTitle, findsOneWidget);
      expect(skeleton, findsOneWidget);
      expect(
        tester.getTopLeft(skeleton).dy,
        greaterThan(tester.getBottomLeft(find.text('Minh Anh')).dy),
      );
      await expectDetailUsable(1);

      pending.single.completeError(Exception('Mất mạng'));
      await tester.pumpAndSettle();
      expect(skeleton, findsNothing);
      expect(sectionTitle, findsOneWidget);
      expect(find.text('Không thể tải tin tương tự'), findsOneWidget);
      await expectDetailUsable(2);

      await tester.ensureVisible(retryButton);
      await tester.pumpAndSettle();
      await tester.tap(retryButton);
      await pumpLoading(tester);
      expect(skeleton, findsOneWidget);
      expect(find.text('Không thể tải tin tương tự'), findsNothing);
      expect(pending, hasLength(2));
      expect(detailReads, 1);

      pending.last.complete(createSampleExploreListings(referenceTime: now));
      await tester.pumpAndSettle();
      expect(skeleton, findsNothing);
      expect(similarIds(tester), ['listing_005', 'listing_006']);
    },
  );

  testWidgets('Gợi ý tải song song khi đã có sẵn tin và chỉ gọi một lần', (
    tester,
  ) async {
    await usePhone(tester);
    final gate = Completer<void>();
    final repo = _SpyRepository(referenceTime: now)
      ..beforeGetById = (_) => gate.future;
    final samples = createSampleExploreListings(referenceTime: now);
    await tester.pumpWidget(
      detailApp(repo, 'listing_001', initialListing: samples.first),
    );
    await tester.pumpAndSettle();

    // Chi tiết chưa xác nhận nhưng gợi ý đã có.
    expect(shareButton, findsNothing);
    expect(similarIds(tester), ['listing_005', 'listing_006']);

    gate.complete();
    await tester.pumpAndSettle();
    expect(shareButton, findsOneWidget);
    expect(repo.filters, hasLength(1));
  });

  testWidgets('Danh mục vừa đổi trên máy chủ thì tải lại gợi ý theo bản mới', (
    tester,
  ) async {
    await usePhone(tester);
    final repo = _SpyRepository(referenceTime: now);
    final samples = createSampleExploreListings(referenceTime: now);
    await tester.pumpWidget(
      detailApp(
        repo,
        'listing_001',
        initialListing: samples.first.copyWith(categoryId: 'electronics'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      [for (final filter in repo.filters) filter.categoryId],
      ['electronics', 'textbooks'],
    );
    expect(similarIds(tester), ['listing_005', 'listing_006']);
  });

  testWidgets('Skeleton cao bằng thẻ thật ở cỡ chữ thường và cỡ chữ lớn', (
    tester,
  ) async {
    await usePhone(tester);
    final item = createSampleExploreListings(referenceTime: now).first
        .copyWith(title: 'Giáo trình Giải tích dành cho sinh viên năm nhất');
    for (final scale in [1.0, 2.0]) {
      Widget section(List<ExploreListing>? listings) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: SimilarListingsSection(
              listings: listings,
              now: now,
              onSelected: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(section(null));
      final loading = tester.getSize(find.byType(SimilarListingsSection));
      await tester.pumpWidget(section([item]));
      final loaded = tester.getSize(find.byType(SimilarListingsSection));
      expect(loading.height, moreOrLessEquals(loaded.height, epsilon: 1));
    }
  });

  testWidgets('Kết quả chậm của A không hiện trên B hoặc sau khi rời màn', (
    tester,
  ) async {
    await usePhone(tester);
    final samples = createSampleExploreListings(referenceTime: now);
    final pending = <String, Completer<List<ExploreListing>>>{};
    final repo = _SpyRepository(referenceTime: now)
      ..onGetListings = (filter) =>
          (pending[filter.categoryId!] = Completer()).future;

    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await pumpLoading(tester);
    await tester.pumpWidget(detailApp(repo, 'listing_002'));
    await pumpLoading(tester);
    expect(find.text('Tai nghe Sony'), findsOneWidget);

    pending['textbooks']!.complete(samples);
    await pumpLoading(tester);
    expect(find.byType(ListingCard), findsNothing);
    expect(skeleton, findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    pending['electronics']!.complete(samples);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đổi sang tin khác thì bỏ ngay gợi ý cũ', (tester) async {
    await usePhone(tester);
    final repo = _SpyRepository(referenceTime: now);
    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await tester.pumpAndSettle();
    expect(sectionTitle, findsOneWidget);

    final gate = Completer<void>();
    repo.beforeGetById = (_) => gate.future;
    final next = (await tester.runAsync(
      () =>
          InMemoryExploreRepository(referenceTime: now)
              .getListingById('listing_002'),
    ))!;
    await tester.pumpWidget(
      detailApp(repo, 'listing_002', initialListing: next),
    );
    await tester.pump();
    expect(find.text('Tai nghe Sony'), findsOneWidget);
    expect(sectionTitle, findsNothing);
    expect(shareButton, findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(shareButton, findsOneWidget);
  });

  testWidgets('Vuốt ảnh cập nhật bộ đếm và không tải lại gợi ý', (
    tester,
  ) async {
    await usePhone(tester);
    final samples = createSampleExploreListings(referenceTime: now);
    final repo = _SpyRepository(
      initialListings: [
        samples.first.copyWith(
          imageUrls: [
            'assets/explore/calculus.jpg',
            'assets/explore/desk_lamp.jpg',
          ],
        ),
        ...samples.skip(1),
      ],
    );
    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await tester.pumpAndSettle();

    // Bắt đầu vuốt ở khoảng trống giữa hàng nút.
    await tester.dragFrom(const Offset(200, 36), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(repo.filters, hasLength(1));
  });

  testWidgets('Chữ lớn trên màn hẹp không tràn và cuộn ngang tới tin cuối', (
    tester,
  ) async {
    await usePhone(tester, const Size(320, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final base = createSampleExploreListings(referenceTime: now).first;
    final repo = _SpyRepository(
      initialListings: [
        base,
        for (var i = 0; i < 12; i++)
          base.copyWith(
            id: 'extra_${i.toString().padLeft(2, '0')}',
            title: 'Giáo trình Giải tích dành cho sinh viên năm nhất $i',
            price: 1250000000,
          ),
      ],
    );
    await tester.pumpWidget(detailApp(repo, 'listing_001'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      sectionTitle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(similarIds(tester), hasLength(10));

    final last = find.byKey(const ValueKey('similar_listing_extra_09'));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getRect(last).right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Thẻ tin tương tự rộng ra khi Android phóng chữ phi tuyến', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: _NonLinearTextScaler(),
          ),
          child: Scaffold(
            body: SimilarListingsSection(
              listings: createSampleExploreListings(referenceTime: now),
              now: now,
              onSelected: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ListingCard).first).width, 312);
  });

  testWidgets('Đóng không gửi, chạm biểu tượng sao chép chỉ lấy URL', (
    tester,
  ) async {
    await usePhone(tester, const Size(320, 640));
    final messenger = tester.binding.defaultBinaryMessenger;
    final copied = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    var launches = 0;
    await tester.pumpWidget(
      detailApp(
        _SpyRepository(referenceTime: now),
        'listing_001',
        onShare: (_, _) async => launches++,
      ),
    );
    await tester.pumpAndSettle();
    await openShare(tester);
    expect(find.text('Chia sẻ tin'), findsOneWidget);
    expect(find.text(expectedLink), findsNothing);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    await openShare(tester);
    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pumpAndSettle();
    expect(copied, [expectedLink]);
    expect(launches, 0);
    expect(find.text('Đã sao chép liên kết'), findsOneWidget);
  });

  testWidgets('Chỉ chia sẻ sau khi xác nhận và dùng dữ liệu mới nhất', (
    tester,
  ) async {
    await usePhone(tester);
    final gate = Completer<void>();
    final repo = _SpyRepository(referenceTime: now)
      ..beforeGetById = (_) => gate.future;
    final stale = createSampleExploreListings(referenceTime: now).first
        .copyWith(title: 'Tiêu đề cũ', price: 1);
    final shared = <String>[];
    await tester.pumpWidget(
      detailApp(
        repo,
        'listing_001',
        initialListing: stale,
        currentUserId: 'seller_minh_anh',
        onShare: (text, _) async => shared.add(text),
      ),
    );
    await tester.pump();
    expect(find.text('Tiêu đề cũ'), findsOneWidget);
    expect(shareButton, findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    await shareViaApps(tester);
    await tester.pumpAndSettle();
    expect(shared.single, expectedLink);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Mở bảng chia sẻ lỗi thì báo và bấm lại được', (tester) async {
    await usePhone(tester);
    var attempts = 0;
    await tester.pumpWidget(
      detailApp(
        _SpyRepository(referenceTime: now),
        'listing_001',
        onShare: (_, _) async {
          if (++attempts == 1) throw PlatformException(code: 'error');
        },
      ),
    );
    await tester.pumpAndSettle();

    await shareViaApps(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('Không thể chia sẻ liên kết. Vui lòng thử lại.'),
      findsOneWidget,
    );
    await shareViaApps(tester);
    await tester.pumpAndSettle();
    expect(attempts, 2);
  });

  testWidgets('Mặc định gọi bảng chia sẻ hệ thống chỉ với văn bản', (
    tester,
  ) async {
    await usePhone(tester);
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return ''; // Người dùng đóng bảng chia sẻ.
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(
        home: ListingDetailScreen(
          listingId: 'listing_001',
          repository: _SpyRepository(referenceTime: now),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shareViaApps(tester);
    await tester.pumpAndSettle();

    final arguments = calls.single.arguments as Map;
    expect(arguments['text'], expectedLink);
    expect(arguments['uri'], isNull);
    expect(arguments['subject'], isNull);
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Hàng nút giữ thứ tự Chia sẻ, Tim, Báo cáo và ẩn với chủ tin', (
    tester,
  ) async {
    await usePhone(tester, const Size(320, 640));
    Widget bar({required bool isOwnListing}) => MaterialApp(
      home: Scaffold(
        body: ListingDetailTopBar(
          isOwnListing: isOwnListing,
          onBack: () {},
          onShare: (_) {},
          favoriteAction: const ListingDetailCircleButton(
            tooltip: 'Tim',
            icon: Icons.favorite_border,
            onPressed: null,
          ),
          reportAction: const ListingDetailCircleButton(
            tooltip: 'Báo cáo',
            icon: Icons.flag_outlined,
            onPressed: null,
          ),
        ),
      ),
    );

    await tester.pumpWidget(bar(isOwnListing: false));
    final lefts = [
      for (final name in ['Quay lại', 'Chia sẻ', 'Tim', 'Báo cáo'])
        tester.getTopLeft(find.byTooltip(name)).dx,
    ];
    expect(lefts, [...lefts]..sort());

    await tester.pumpWidget(bar(isOwnListing: true));
    expect(find.byTooltip('Chia sẻ'), findsOneWidget);
    expect(find.byTooltip('Tim'), findsNothing);
    expect(find.byTooltip('Báo cáo'), findsNothing);
  });
}
