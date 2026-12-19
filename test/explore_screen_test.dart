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
}
