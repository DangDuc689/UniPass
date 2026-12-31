import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/app/profile_gate.dart';
import 'package:unipass/features/auth/auth_service.dart';
import 'package:unipass/features/profile/profile_screen.dart';
import 'package:unipass/features/profile/edit_profile_screen.dart';
import 'package:unipass/features/profile/profile_service.dart';

class _Access extends Fake implements AuthService {
  bool locked = false;
  @override
  Future<Map<String, dynamic>> readAccess(String userId) async => {
    'role': 'student',
    'is_locked': locked,
  };
}

class _Profiles extends ProfileService {
  _Profiles() : super('test');
  bool offline = false;
  int saves = 0;
  Completer<void>? delay;
  StudentProfile data = const StudentProfile(
    'An',
    '',
    'test@example.com',
    null,
    null,
  );

  @override
  Future<StudentProfile> read() async {
    if (offline) throw TimeoutException('offline');
    return data;
  }

  @override
  Future<StudentProfile> save(
    StudentProfile old,
    String name,
    String school,
    Uint8List? photo,
  ) async {
    saves++;
    await delay?.future;
    if (offline) throw TimeoutException('offline');
    return data = StudentProfile(name, school, old.email, null, photo);
  }
}

void main() {
  late _Profiles profiles;
  late int selected;
  setUp(() {
    profiles = _Profiles();
    selected = 3;
  });
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            service: profiles,
            onTab: (tab) => selected = tab,
            onSignOut: () => selected = -1,
            onEditing: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  final fields = find.byType(TextFormField);

  test('Nhận dạng ảnh theo chữ ký và giới hạn đúng 2 MiB', () {
    final jpeg = Uint8List(2097152)..setAll(0, [255, 216, 255]);
    expect(avatarExtension(jpeg), 'jpg');
    expect(
      avatarExtension(Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10])),
      'png',
    );
    for (final invalid in [
      Uint8List(2097153)..setAll(0, [255, 216, 255]),
      Uint8List.fromList([137, 80, 0, 0, 0, 0, 0, 0]),
      Uint8List.fromList([71, 73, 70, 56, 57, 97, 0, 0]),
      Uint8List(0),
    ]) {
      expect(() => avatarExtension(invalid), throwsFormatException);
    }
  });

  testWidgets('Tên 80 và trường 120 ký tự Unicode sau khi trim', (t) async {
    await open(t);
    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.enterText(fields.first, '\u00a0\u3000');
    await t.enterText(fields.at(1), '\ufeff');
    await tap(t, 'Lưu thay đổi');
    expect(find.textContaining('Vui lòng nhập'), findsOneWidget);
    await t.enterText(fields.first, '📖' * 81);
    await t.enterText(fields.at(1), 'Đ' * 121);
    await tap(t, 'Lưu thay đổi');
    expect(find.textContaining('Tối đa'), findsNWidgets(2));
    expect(profiles.saves, 0);
    final name = '📖' * 80;
    final school = 'Đ' * 120;
    await t.enterText(fields.first, ' $name ');
    await t.enterText(fields.at(1), ' $school ');
    await t.pumpAndSettle();
    expect(find.textContaining('Tối đa'), findsNothing);
    expect(profiles.saves, 0);
    await tap(t, 'Lưu thay đổi');
    expect(profiles.data.name, name);
    expect(profiles.data.school, school);
  });

  testWidgets('Chỉ sửa tên khi chưa có trường và xóa trường đã lưu', (t) async {
    await open(t);
    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.enterText(fields.first, 'An A');
    await tap(t, 'Lưu thay đổi');
    expect(profiles.data.name, 'An A');
    expect(find.text('Chưa cập nhật trường'), findsOneWidget);

    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.enterText(fields.at(1), 'HUTECH');
    await tap(t, 'Lưu thay đổi');
    expect(profiles.data.school, 'HUTECH');
    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.enterText(fields.at(1), '  \u00a0 ');
    await tap(t, 'Lưu thay đổi');
    expect(profiles.data.school, isEmpty);
    expect(find.text('Chưa cập nhật trường'), findsOneWidget);
  });

  testWidgets('Back và nút quay lại chỉ hỏi khi còn bản nháp', (t) async {
    await open(t);
    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.enterText(fields.first, 'An mới');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tap(t, 'Tiếp tục chỉnh sửa');
    expect(find.text('An mới'), findsOneWidget);
    await t.enterText(fields.first, 'An');
    await t.enterText(fields.at(1), 'HUTECH');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tap(t, 'Bỏ thay đổi');
    expect(find.text('Chưa cập nhật trường'), findsOneWidget);
    expect(profiles.saves, 0);

    await tap(t, 'Chỉnh sửa hồ sơ');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsNothing);
    expect(fields, findsNothing);
  });

  testWidgets(
    'Quay lại từ thư viện ảnh giữ bản nháp nhưng khóa tài khoản vẫn chặn sửa',
    (t) async {
      final access = _Access();
      final session = Session(
        accessToken: 'test',
        tokenType: 'bearer',
        user: const User(
          id: 'test',
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '',
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          home: ProfileGate(
            auth: access,
            session: session,
            adminBuilder: (_) => fail('Sinh viên không được mở màn quản trị'),
            onSignOut: () {},
            student: EditProfileScreen(
              profile: profiles.data,
              service: profiles,
              onClose: (_) {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(fields.first, 'Bản nháp');
      Future<void> resume() async {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await t.pump();
        expect(find.text('Bản nháp'), findsNothing);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
      }

      await resume();
      expect(find.text('Bản nháp'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      access.locked = true;
      await resume();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('bị khóa'), findsOneWidget);
      expect(fields, findsNothing);
    },
  );

  testWidgets('Lỗi tải, thử lại, hồ sơ thiếu trường, chuyển tab và đăng xuất', (
    t,
  ) async {
    profiles.offline = true;
    await open(t);
    profiles.offline = false;
    await tap(t, 'Thử lại');
    expect(find.text('+ Đăng tin'), findsNothing);
    expect(find.text('UniPass', findRichText: true), findsNothing);
    expect(find.image(const AssetImage('assets/auth/logo.png')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xfffdcf4b),
      ),
      findsNothing,
    );
    expect(find.text('Chưa cập nhật trường'), findsOneWidget);
    expect(find.text('test@example.com'), findsOneWidget);
    await tap(t, 'Tin của tôi');
    expect(selected, 1);
    await tap(t, 'Tin nhắn');
    expect(selected, 2);
    await tap(t, 'Đăng xuất');
    expect(selected, -1);
  });

  testWidgets(
    'Email chỉ đọc, từ chối tên trống, giữ bản nháp khi lỗi và lưu lại',
    (t) async {
      t.view.physicalSize = const Size(360, 560);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await open(t);
      await tap(t, 'Chỉnh sửa hồ sơ');
      expect(t.widget<TextField>(find.byType(TextField).last).readOnly, isTrue);
      await t.enterText(fields.first, '   ');
      await tap(t, 'Lưu thay đổi');
      expect(profiles.saves, 0);
      expect(find.textContaining('Vui lòng nhập'), findsOneWidget);
      await t.enterText(fields.first, '  An A ');
      await t.pumpAndSettle();
      expect(find.textContaining('Vui lòng nhập'), findsNothing);
      await t.enterText(fields.at(1), 'HUTECH');
      profiles.offline = true;
      await tap(t, 'Lưu thay đổi');
      expect(find.textContaining('Không thể lưu'), findsOneWidget);
      expect(find.text('  An A '), findsOneWidget);
      profiles.offline = false;
      await tap(t, 'Lưu thay đổi');
      expect(find.text('An A'), findsOneWidget);
      expect(find.text('HUTECH'), findsOneWidget);
      expect(find.text('Đã lưu thay đổi hồ sơ'), findsOneWidget);
    },
  );

  testWidgets(
    'Hủy chọn giữ ảnh vừa chọn, ngăn lưu lặp và bỏ phản hồi sau dispose',
    (t) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      int picks = 0;
      bool closed = false;
      await t.pumpWidget(
        MaterialApp(
          home: EditProfileScreen(
            profile: profiles.data,
            service: profiles,
            onClose: (_) => closed = true,
            pick: () async => picks++ == 0 ? bytes : null,
          ),
        ),
      );
      await tap(t, 'Đổi ảnh đại diện');
      await tap(t, 'Đổi ảnh đại diện');
      expect(find.byType(Image), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      await tap(t, 'Tiếp tục chỉnh sửa');
      expect(find.byType(Image), findsOneWidget);
      expect(closed, isFalse);
      expect(profiles.saves, 0);
      profiles.delay = Completer();
      await tap(t, 'Lưu thay đổi');
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await t.pumpWidget(const SizedBox());
      profiles.delay!.complete();
      await t.pumpAndSettle();
      expect(profiles.data.photo, bytes);
      expect(profiles.data.school, isEmpty);
      expect(closed, isFalse);
      expect(t.takeException(), isNull);
    },
  );
}
