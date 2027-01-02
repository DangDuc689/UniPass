import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/admin/data/admin_repository.dart';
import 'package:unipass/features/explore/data/explore_repository.dart';
import 'package:unipass/features/explore/listing_detail_screen.dart';
import 'package:unipass/features/reports/listing_report.dart';

import '../../tool/admin_demo.dart';

void main() {
  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> detail(WidgetTester t, String user, SubmitReport submit) async {
    await t.pumpWidget(
      MaterialApp(
        home: ListingDetailScreen(
          listingId: 'listing_001',
          repository: InMemoryExploreRepository(referenceTime: DateTime(2027)),
          currentUserId: user,
          onSubmitReport: submit,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Chủ tin không có nút báo cáo', (t) async {
    await detail(t, 'seller_minh_anh', (_, _, _) async => fail('Chủ tin'));
    expect(find.byKey(const Key('detail_own_listing_notice')), findsOneWidget);
    expect(find.byTooltip('Báo cáo tin'), findsNothing);
  });

  testWidgets('Chọn một trong sáu lý do và gửi ghi chú đã bỏ khoảng trắng', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final sent = <(String, ReportReason, String?)>[];
    await detail(
      t,
      'buyer',
      (id, reason, note) async => sent.add((id, reason, note)),
    );
    await tap(t, find.byTooltip('Báo cáo tin'));
    for (final reason in ReportReason.values) {
      expect(find.text(reason.label), findsOneWidget);
    }
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Gửi báo cáo'),
          )
          .onPressed,
      isNull,
    );
    await tap(t, find.text('Lừa đảo'));
    await t.enterText(find.byType(TextField), '  Đòi cọc  ');
    await tap(t, find.text('Gửi báo cáo'));
    expect(sent, [('listing_001', ReportReason.fraud, 'Đòi cọc')]);
    expect(find.text('Đã gửi báo cáo cho quản trị viên.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Ghi chú tùy chọn, giữ hộp thoại khi bị từ chối', (t) async {
    await detail(t, 'buyer', (_, _, note) async {
      if (note != null) fail('Ghi chú phải là null');
      throw const ReportException('Báo cáo đang chờ.');
    });
    await tap(t, find.byTooltip('Báo cáo tin'));
    await tap(t, find.text('Khác'));
    await tap(t, find.text('Gửi báo cáo'));
    expect(find.text('Báo cáo đang chờ.'), findsOneWidget);
    await tap(t, find.text('Hủy'));
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final hide in [true, false]) {
    testWidgets('Gom 2 lượt, xác nhận và đóng nhóm với hide=$hide', (t) async {
      final repo = DemoAdminRepository();
      await t.pumpWidget(
        MaterialApp(
          home: AdminScreen(repository: repo, onSignOut: () {}),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.widgetWithText(Tab, 'Báo cáo'));
      expect(find.text('Vé sự kiện'), findsOneWidget);
      expect(find.text('2 lượt báo cáo'), findsOneWidget);
      expect(find.text('Lừa đảo · Spam'), findsOneWidget);
      final action = find.byKey(
        ValueKey(hide ? 'hide-ticket' : 'dismiss-ticket'),
      );
      await tap(t, action);
      await tap(t, find.text('Hủy'));
      expect(action, findsOneWidget);
      await tap(t, action);
      await tap(
        t,
        find.widgetWithText(FilledButton, hide ? 'Ẩn tin' : 'Bỏ qua'),
      );
      expect(action, findsNothing);
      expect(find.text('Tai nghe Sony'), findsOneWidget);
      final item = (await repo.getListings()).first;
      expect(item.saleStatus, 'active');
      expect(item.isHidden, hide);
      final status = hide ? ReportStatus.resolved : ReportStatus.dismissed;
      await tap(t, find.widgetWithText(ChoiceChip, status.label));
      expect(find.text('2 lượt báo cáo'), findsOneWidget);
      expect(action, findsNothing);
      await tap(t, find.widgetWithText(Tab, 'Tin đăng'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('action-ticket')),
          matching: find.text(hide ? 'Hiện lại' : 'Ẩn tin'),
        ),
        findsOneWidget,
      );
    });
  }
}
