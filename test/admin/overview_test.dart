import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/admin/data/admin_repository.dart';
import 'package:unipass/features/reports/listing_report.dart';

import '../../tool/admin_demo.dart';

class _RetryRepository extends DemoAdminRepository {
  final first = Completer<AdminOverview>();
  @override
  Future<AdminOverview> getOverview() =>
      first.isCompleted ? super.getOverview() : first.future;
}

void main() {
  late DemoAdminRepository repo;
  setUp(() => repo = DemoAdminRepository());

  Future<void> open(WidgetTester t, {double width = 390}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: AdminScreen(repository: repo, onSignOut: () {}),
      ),
    );
    await t.pump();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Finder metric(AdminMetric metric) =>
      find.byKey(ValueKey('metric-${metric.name}'));

  void count(AdminMetric key, int value) {
    expect(
      find.descendant(of: metric(key), matching: find.text('$value')),
      findsOneWidget,
    );
  }

  void selected(WidgetTester t, String label) {
    final chip = find.widgetWithText(ChoiceChip, label);
    expect(t.widget<ChoiceChip>(chip).selected, isTrue);
    expect(chip.hitTestable(), findsOneWidget);
  }

  testWidgets('Tổng quan đứng đầu, đủ 10 ô và kéo để đọc lại cả ba nhóm', (
    t,
  ) async {
    await open(t, width: 320);
    await t.pumpAndSettle();
    expect(t.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
    for (final key in AdminMetric.values) {
      expect(metric(key), findsOneWidget);
    }
    count(AdminMetric.visible, 4);
    count(AdminMetric.hidden, 1);
    count(AdminMetric.pending, 3);
    count(AdminMetric.locked, 1);
    await repo.setHidden('ticket', true);
    await repo.setLocked('ma', true);
    repo.addReport('headphones', ReportReason.other);
    await t.drag(find.byType(ListView), const Offset(0, 410));
    await t.pumpAndSettle();
    count(AdminMetric.visible, 3);
    count(AdminMetric.hidden, 2);
    count(AdminMetric.pending, 4);
    count(AdminMetric.locked, 2);
  });

  testWidgets('Đang tải, lỗi và thử lại', (t) async {
    final retry = _RetryRepository();
    repo = retry;
    await open(t);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    retry.first.completeError(Exception());
    await t.pumpAndSettle();
    expect(find.text('Không tải được tổng quan.'), findsOneWidget);
    await tap(t, find.text('Thử lại'));
    count(AdminMetric.students, 5);
  });

  for (final (key, label, visible, absent) in [
    (AdminMetric.listings, 'Tất cả', 'ticket', null),
    (AdminMetric.visible, 'Đang hiện', 'ticket', 'bag'),
    (AdminMetric.hidden, 'Đã ẩn', 'bag', 'ticket'),
    (AdminMetric.free, 'Cho tặng', 'lamp', 'ticket'),
    (AdminMetric.recentListings, 'Mới trong 7 ngày', 'book', 'bag'),
    (AdminMetric.students, 'Tất cả', 'ma', null),
    (AdminMetric.locked, 'Đã khóa', 'tk', 'ma'),
    (AdminMetric.recentStudents, 'Mới trong 7 ngày', 'ma', 'tk'),
  ]) {
    testWidgets('Chuyển tab và lọc từ ô ${key.label}', (t) async {
      await open(t);
      await t.pumpAndSettle();
      await tap(t, metric(key));
      selected(t, label);
      expect(find.byKey(ValueKey('action-$visible')), findsOneWidget);
      if (absent != null) {
        expect(find.byKey(ValueKey('action-$absent')), findsNothing);
      }
    });
  }

  testWidgets('Báo cáo chờ, đã xử lý trong 7 ngày và chi tiết từng tin', (
    t,
  ) async {
    await repo.processReports('headphones', hide: true);
    await open(t);
    await t.pumpAndSettle();
    count(AdminMetric.resolved, 1);
    await tap(t, metric(AdminMetric.resolved));
    selected(t, 'Đã xử lý');
    expect(find.text('7 ngày qua'), findsOneWidget);
    expect(find.text('Tai nghe Sony'), findsOneWidget);
    await tap(t, find.widgetWithText(Tab, 'Tổng quan'));
    await tap(t, metric(AdminMetric.pending));
    selected(t, 'Chờ xử lý');
    expect(find.text('2 lượt báo cáo'), findsOneWidget);
    expect(find.text('7 ngày qua'), findsNothing);
  });

  testWidgets('Mở đúng mã từ hai danh sách mới nhất và xóa bộ lọc', (t) async {
    await open(t);
    await t.pumpAndSettle();
    await tap(t, find.byKey(const ValueKey('latest-report-0')));
    expect(find.text('Tin đã chọn'), findsOneWidget);
    expect(find.text('Vé sự kiện'), findsOneWidget);
    expect(find.text('Tai nghe Sony'), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, 'Chờ xử lý'));
    expect(find.text('Tai nghe Sony'), findsOneWidget);
    await tap(t, find.widgetWithText(Tab, 'Tổng quan'));
    final book = find.byKey(const ValueKey('latest-listing-book'));
    await t.scrollUntilVisible(
      book,
      180,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tap(t, book);
    expect(find.byKey(const ValueKey('action-book')), findsOneWidget);
    expect(find.byKey(const ValueKey('action-ticket')), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, 'Tất cả'));
    expect(find.byKey(const ValueKey('action-ticket')), findsOneWidget);
  });
}
