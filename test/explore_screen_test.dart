import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/explore/explore_screen.dart';
import 'package:unipass/features/explore/listing_card.dart';

void main() {
  testWidgets('Khám phá hiển thị hai cột tin với ảnh và giá tiền Việt', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExploreScreen())),
    );

    final cards = find.byType(ListingCard);
    expect(cards, findsNWidgets(4));
    expect(find.byType(Image), findsNWidgets(4));
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.text('85.000 đ'), findsOneWidget);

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
    final lastTitle = find.text('Balo vải canvas');
    await tester.ensureVisible(lastTitle);
    await tester.pumpAndSettle();
    expect(lastTitle.hitTestable(), findsOneWidget);
  });

  testWidgets('Khám phá giữ trạng thái trống khi không có tin', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ExploreScreen(listings: [])),
      ),
    );
    expect(find.text('Chưa có tin bán'), findsOneWidget);
    expect(find.byType(ListingCard), findsNothing);
  });

  testWidgets('Lọc ngay theo tiêu đề, bỏ qua hoa thường và dấu tiếng Việt', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExploreScreen())),
    );
    final search = find.byType(TextField);

    await tester.enterText(search, '  GIAI   tich  ');
    await tester.pump();
    expect(find.text('1 kết quả'), findsOneWidget);
    expect(find.text('Giáo trình Giải tích 1'), findsOneWidget);
    expect(find.byType(ListingCard), findsOneWidget);

    await tester.enterText(search, 'ba');
    await tester.pump();
    expect(find.text('2 kết quả'), findsOneWidget);
    expect(find.text('Đèn bàn học'), findsOneWidget);
    expect(find.text('Balo vải canvas'), findsOneWidget);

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
    expect(find.byType(ListingCard), findsNWidgets(4));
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
}
