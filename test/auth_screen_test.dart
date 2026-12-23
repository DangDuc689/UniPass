import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/unipass_app.dart';

void main() {
  final fields = find.byType(TextFormField);
  Future<void> tap(WidgetTester tester, String title) async {
    final button = find.widgetWithText(
      title == 'Đăng ký' ? TextButton : FilledButton,
      title,
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('Liên kết đăng nhập quay lại đúng biểu mẫu ban đầu', (
    tester,
  ) async {
    await tester.pumpWidget(const UniPassApp());
    await tester.pumpAndSettle();
    await tester.enterText(fields.first, 'an@example.com');
    await tap(tester, 'Đăng ký');
    final link = find.widgetWithText(TextButton, 'Đăng nhập');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('an@example.com'), findsOneWidget);
    expect(Navigator.canPop(tester.element(fields.first)), isFalse);
  });

  testWidgets('Mở đăng nhập, kiểm tra email và không tạo phiên', (
    tester,
  ) async {
    await tester.pumpWidget(const UniPassApp());
    await tester.pumpAndSettle();
    expect(fields, findsNWidgets(2));
    await tap(tester, 'Đăng nhập');
    expect(find.text('Vui lòng nhập email.'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    await tester.enterText(fields.first, 'an@');
    await tester.enterText(fields.last, 'secret');
    await tester.pumpAndSettle();
    expect(find.text('Email không hợp lệ.'), findsOneWidget);
    await tester.tap(find.byTooltip('Hiện mật khẩu'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
      isFalse,
    );
    await tester.enterText(fields.first, 'an+test@gmail.com');
    await tester.showKeyboard(fields.last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Chưa kết nối dịch vụ xác thực.'), findsOneWidget);
    expect(find.text('Khám phá'), findsNothing);
  });

  testWidgets('Đăng ký trên màn hình nhỏ, xác nhận mật khẩu và quay lại', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const UniPassApp());
    await tester.pumpAndSettle();
    await tap(tester, 'Đăng ký');
    await tap(tester, 'Tạo tài khoản');
    expect(find.text('Vui lòng nhập tên hiển thị.'), findsOneWidget);
    expect(find.text('Vui lòng nhập lại mật khẩu.'), findsOneWidget);
    for (final (index, value) in [
      'An',
      'an@example.com',
      'abc123',
      'abc124',
    ].indexed) {
      await tester.enterText(fields.at(index), value);
    }
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu không khớp.'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    await tester.pumpAndSettle();
    final eye = find.byTooltip('Hiện mật khẩu').last;
    await tester.ensureVisible(eye);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText).at(2)).obscureText,
      isTrue,
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
      isFalse,
    );
    await tester.enterText(fields.at(2), 'abc124');
    await tap(tester, 'Tạo tài khoản');
    expect(find.text('Chưa kết nối dịch vụ xác thực.'), findsOneWidget);
    expect(fields, findsNWidgets(4));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(fields, findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
