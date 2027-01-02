import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/admin/admin_screen.dart';
import 'package:unipass/features/categories/category_admin_tab.dart';

import '../../tool/admin_demo.dart';

class _FailingRepository extends DemoAdminRepository {
  @override
  Future<void> setHidden(String listingId, bool hidden) async =>
      throw Exception();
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
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(Tab, 'Tin đăng'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Finder action(String id) => find.byKey(ValueKey('action-$id'));
  Finder confirm(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('Hủy, ẩn, lọc và hiện lại tin vẫn giữ trạng thái bán', (t) async {
    await open(t);
    await tap(t, action('ticket'));
    expect(find.text('Ẩn tin đăng?'), findsOneWidget);
    await tap(t, find.text('Hủy'));
    expect((await repo.getListings()).first.isHidden, isFalse);
    await tap(t, action('ticket'));
    await tap(t, confirm('Ẩn tin'));
    final ticket = (await repo.getListings()).first;
    expect(ticket.isHidden, isTrue);
    expect(ticket.saleStatus, 'active');
    await tap(t, find.widgetWithText(ChoiceChip, 'Đang hiện'));
    expect(action('ticket'), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, 'Đã ẩn'));
    await tap(t, action('ticket'));
    expect((await repo.getListings()).first.isHidden, isFalse);
    expect(action('ticket'), findsNothing);
  });
  testWidgets('Tìm tiêu đề, tên hoặc email và khóa, mở khóa trên màn nhỏ', (
    t,
  ) async {
    await open(t, width: 320);
    await t.enterText(find.byType(TextField), 'giẢi tích');
    await t.pumpAndSettle();
    expect(action('book'), findsOneWidget);
    expect(action('ticket'), findsNothing);
    await tap(t, find.text('Tài khoản'));
    await t.enterText(find.byType(TextField), 'MINHANH@');
    await t.pumpAndSettle();
    expect(action('hn'), findsNothing);
    await tap(t, action('ma'));
    await tap(t, confirm('Khóa'));
    expect((await repo.getAccounts()).first.isLocked, isTrue);
    await tap(t, find.widgetWithText(ChoiceChip, 'Đã khóa'));
    await tap(t, action('ma'));
    expect((await repo.getAccounts()).first.isLocked, isFalse);
    expect(find.text('Không có kết quả phù hợp.'), findsOneWidget);
  });
  testWidgets('Tích hợp tab danh mục #7', (t) async {
    await open(t);
    await tap(t, find.text('Danh mục'));
    expect(find.byType(CategoryAdminTab), findsOneWidget);
    await tap(t, find.byTooltip('Ẩn Giáo trình'));
    expect(
      (await repo.categories.getActiveCategories()).any(
        (c) => c.id == 'textbooks',
      ),
      isFalse,
    );
  });
  testWidgets('Lỗi ghi không đổi kết quả hiện tại', (t) async {
    repo = _FailingRepository();
    await open(t);
    await tap(t, action('ticket'));
    await tap(t, confirm('Ẩn tin'));
    expect(find.textContaining('Cập nhật thất bại'), findsOneWidget);
    expect((await repo.getListings()).first.isHidden, isFalse);
  });
}
