import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unipass/app/student_shell.dart';

void main() {
  testWidgets('Mở Khám phá và chuyển qua các tab sinh viên', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StudentShell()));
    expect(find.text('Chưa có tin bán'), findsOneWidget);

    for (final (label, heading) in [
      ('Tin của tôi', 'Bạn chưa đăng tin nào'),
      ('Tin nhắn', 'Chưa có cuộc trò chuyện'),
      ('Hồ sơ', 'Hồ sơ cá nhân'),
      ('Khám phá', 'Chưa có tin bán'),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
    }
  });
}
