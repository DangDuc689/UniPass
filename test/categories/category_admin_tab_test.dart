import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/features/categories/data/category_repository.dart';

import '../../tool/category_demo.dart';

void main() {
  late InMemoryCategoryRepository repo;
  setUp(() => repo = InMemoryCategoryRepository());

  Future<void> open(WidgetTester tester, {double width = 390}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(CategoryDemo(repository: repo));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Thêm danh mục, kiểm tra mã trùng, hiển thị trong bộ lọc', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Thêm'));
    final save = find.widgetWithText(FilledButton, 'Thêm danh mục');
    await tap(tester, save);
    expect(find.text('Vui lòng nhập tên danh mục.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Thể thao');
    await tester.enterText(find.byType(TextFormField).last, 'textbooks');
    await tap(tester, save);
    expect(find.text('Mã danh mục đã tồn tại.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'thethao');
    await tap(tester, save);
    expect(find.byType(TextFormField), findsNothing);
    expect((await repo.getActiveCategories()).last.id, 'thethao');
  });

  testWidgets('Sửa tên giữ nguyên mã, ẩn và hiện lại trên màn nhỏ', (
    tester,
  ) async {
    await open(tester, width: 320);
    await tap(tester, find.byTooltip('Sửa Giáo trình'));
    final code = tester.widget<TextField>(find.byType(TextField).last);
    expect(code.readOnly, isTrue);
    expect(code.controller!.text, 'textbooks');
    await tester.enterText(find.byType(TextFormField).first, 'Sách cũ');
    await tap(tester, find.byType(Switch));
    await tap(tester, find.text('Lưu thay đổi'));
    expect(
      (await repo.getActiveCategories()).any((c) => c.id == 'textbooks'),
      isFalse,
    );
    await tap(tester, find.byTooltip('Hiện Sách cũ'));
    final book = (await repo.getActiveCategories()).first;
    expect(book.id, 'textbooks');
    expect(book.label, 'Sách cũ');
    await tap(tester, find.byTooltip('Ẩn Sách cũ'));
    expect((await repo.getAllCategories()).first.isHidden, isTrue);
  });

  testWidgets('Hủy chỉnh sửa không ghi dữ liệu', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Sửa Giáo trình'));
    await tester.enterText(find.byType(TextFormField).first, 'Tên chưa lưu');
    await tap(tester, find.text('Hủy'));
    expect((await repo.getAllCategories()).first.label, 'Giáo trình');
  });
}
