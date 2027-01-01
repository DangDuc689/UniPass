import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/app/student_shell.dart';
import 'package:unipass/app/unipass_app.dart';
import 'package:unipass/features/auth/auth_service.dart';
import 'package:unipass/features/admin/admin_screen.dart';

import '../tool/admin_demo.dart';

class _DuplicateEmailClient extends Fake implements GoTrueClient {
  _DuplicateEmailClient(this.code);
  final String code;
  String? redirect;

  @override
  Future<AuthResponse> signUp({
    String? email,
    String? phone,
    required String password,
    String? emailRedirectTo,
    Map<String, dynamic>? data,
    String? captchaToken,
    OtpChannel channel = OtpChannel.sms,
  }) async {
    redirect = emailRedirectTo;
    throw AuthException('internal', code: code);
  }
}

class _TestAuth implements AuthService {
  final events = StreamController<AuthState>.broadcast();
  late final confirmation = Completer<bool>();
  int registrations = 0;
  Completer<void>? pendingLogin;
  String? submittedName;
  String? submittedEmail;

  @override
  Session? session;

  Map<String, dynamic>? profile = {'role': 'student', 'is_locked': false};
  Completer<Map<String, dynamic>?>? pendingProfile;
  int reads = 0;

  @override
  Future<Map<String, dynamic>?> readAccess(String userId) async {
    expect(userId, session!.user.id);
    reads++;
    if (pendingProfile != null) return pendingProfile!.future;
    return profile;
  }

  @override
  Stream<AuthState> get changes => events.stream;

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) {
    registrations++;
    submittedName = displayName;
    submittedEmail = email;
    return confirmation.future;
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (pendingLogin != null) return pendingLogin!.future;
    session = Session(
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
    events.add(AuthState(AuthChangeEvent.signedIn, session));
  }

  @override
  Future<void> signOut() async {
    session = null;
    events.add(const AuthState(AuthChangeEvent.signedOut, null));
  }
}

void main() {
  late _TestAuth auth;
  setUp(() => auth = _TestAuth());
  tearDown(() => auth.events.close());

  Future<void> openSession(WidgetTester tester) async {
    await auth.signIn('an@example.com', 'testing');
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(auth: auth, adminRepository: DemoAdminRepository()),
      ),
    );
    await tester.pumpAndSettle();
  }

  void pauseApp(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  }

  void resumeApp(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('Mất quyền khi đang xác nhận ẩn tin thì đóng cả hộp thoại', (
    tester,
  ) async {
    auth.profile = {'role': 'admin', 'is_locked': false};
    await openSession(tester);
    await tester.tap(find.widgetWithText(Tab, 'Tin đăng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('action-ticket')));
    await tester.pumpAndSettle();
    expect(find.text('Ẩn tin đăng?'), findsOneWidget);
    auth.profile = {'role': 'admin', 'is_locked': true};
    pauseApp(tester);
    await tester.pump();
    resumeApp(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AdminScreen), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('bị khóa'), findsOneWidget);
  });
  testWidgets('Admin vào đúng màn quản trị và có thể đăng xuất', (
    tester,
  ) async {
    auth.profile = {'role': 'admin', 'is_locked': false};
    await openSession(tester);
    expect(find.byType(AdminScreen), findsOneWidget);
    expect(find.byType(StudentShell), findsNothing);
    await tester.tap(find.byTooltip('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Đăng xuất?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('Hủy xác nhận đăng xuất thì vẫn giữ phiên đăng nhập', (
    tester,
  ) async {
    await openSession(tester);
    expect(find.byType(StudentShell), findsOneWidget);

    await tester.tap(find.byTooltip('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(StudentShell), findsOneWidget);
    expect(auth.session, isNotNull);
  });

  testWidgets(
    'Từ chối hồ sơ thiếu, vai trò lạ, thiếu trạng thái và admin bị khóa',
    (tester) async {
      auth.profile = null;
      await openSession(tester);
      expect(find.textContaining('Không tìm thấy hồ sơ'), findsOneWidget);
      for (final row in [
        {'role': 'staff', 'is_locked': false},
        {'role': 'student'},
        {'role': 'admin', 'is_locked': true},
      ]) {
        auth.profile = row;
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(find.byType(StudentShell), findsNothing);
        expect(find.byType(AdminScreen), findsNothing);
        expect(find.text('Thử lại'), findsOneWidget);
      }
      expect(find.textContaining('bị khóa'), findsOneWidget);
    },
  );

  testWidgets('Foreground phải kiểm tra lại, mất mạng không dùng quyền cũ', (
    tester,
  ) async {
    await openSession(tester);
    expect(find.byType(StudentShell), findsOneWidget);
    auth.pendingProfile = Completer();
    pauseApp(tester);
    resumeApp(tester);
    await tester.pump();
    expect(auth.reads, 2);
    expect(find.byType(StudentShell), findsNothing);
    auth.pendingProfile!.completeError(TimeoutException('offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể kiểm tra quyền'), findsOneWidget);
    auth.pendingProfile = null;
    auth.profile = {'role': 'student', 'is_locked': true};
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.textContaining('bị khóa'), findsOneWidget);
    expect(find.byType(StudentShell), findsNothing);
  });

  testWidgets('Quay lại app bỏ quyền cũ và bỏ qua truy vấn đến muộn', (
    tester,
  ) async {
    await openSession(tester);
    expect(find.byType(StudentShell), findsOneWidget);

    Future<void> resume() async {
      pauseApp(tester);
      await tester.pump();
      resumeApp(tester);
      await tester.pumpAndSettle();
    }

    auth.profile = {'role': 'admin', 'is_locked': false};
    await resume();
    expect(find.byType(AdminScreen), findsOneWidget);
    expect(find.byType(StudentShell), findsNothing);

    final slow = Completer<Map<String, dynamic>?>();
    auth.pendingProfile = slow;
    pauseApp(tester);
    await tester.pump();
    resumeApp(tester);
    await tester.pump();
    expect(find.byType(AdminScreen), findsNothing);
    auth.pendingProfile = null;
    auth.profile = {'role': 'admin', 'is_locked': true};
    await resume();
    slow.complete({'role': 'admin', 'is_locked': false});
    await tester.pumpAndSettle();
    expect(find.textContaining('bị khóa'), findsOneWidget);
    expect(find.byType(AdminScreen), findsNothing);
    expect(find.byType(StudentShell), findsNothing);
  });

  testWidgets('Phản hồi admin đến sau đăng xuất không mở lại phiên', (
    tester,
  ) async {
    auth.pendingProfile = Completer();
    await auth.signIn('an@example.com', 'test');
    await tester.pumpWidget(UniPassApp(auth: auth));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
    auth.pendingProfile!.complete({'role': 'admin', 'is_locked': false});
    await tester.pumpAndSettle();
    expect(find.byType(AdminScreen), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  test('Email trùng được xử lý như đăng ký chưa có phiên', () async {
    for (final code in ['email_exists', 'user_already_exists']) {
      final client = _DuplicateEmailClient(code);
      final service = AuthService(client);
      final signedIn = await service.signUp(
        email: 'an@example.com',
        password: 'test',
        displayName: 'An',
      );
      expect(signedIn, isFalse);
      const url = String.fromEnvironment('EMAIL_CONFIRMATION_URL');
      expect(client.redirect, url.isEmpty ? isNull : url);
    }
  });

  testWidgets('Đăng ký một lần, chờ xác nhận rồi đăng nhập và đăng xuất', (
    tester,
  ) async {
    await tester.pumpWidget(UniPassApp(auth: auth));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    Future<void> tap(Finder button) async {
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
    }

    await tap(find.text('Đăng ký'));
    await tester.pumpAndSettle();
    for (final (i, text) in [
      '  An  ',
      ' an@example.com ',
      'testing',
      'testing',
    ].indexed) {
      await tester.enterText(fields.at(i), text);
    }
    await tap(find.byType(FilledButton));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(auth.registrations, 1);
    expect(auth.submittedName, 'An');
    expect(auth.submittedEmail, 'an@example.com');
    auth.confirmation.complete(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('Kiểm tra hộp thư'), findsOneWidget);
    expect(find.textContaining('đã được đăng ký'), findsNothing);
    expect(find.textContaining('Nếu nhận được email xác nhận'), findsOneWidget);
    expect(find.textContaining('Spam'), findsOneWidget);
    expect(find.text('an@example.com'), findsOneWidget);
    expect(find.byType(StudentShell), findsNothing);
    await tester.enterText(fields.last, 'testing');
    await tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsOneWidget);
    expect(CurrentUser.idOf(tester.element(find.byType(StudentShell))), 'test');
    await tap(find.byTooltip('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(fields, findsNWidgets(2));
    expect(find.byType(StudentShell), findsNothing);
    expect(CurrentUser.idOf(tester.element(fields.first)), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsNothing);
  });

  testWidgets('AuthGate bỏ listener cũ và xử lý lỗi làm mới phiên', (
    tester,
  ) async {
    final next = _TestAuth();
    addTearDown(next.events.close);
    await tester.pumpWidget(UniPassApp(auth: auth));
    expect(auth.events.hasListener, isTrue);
    await next.signIn('an@example.com', 'test');
    await tester.pumpWidget(UniPassApp(auth: next));
    expect(auth.events.hasListener, isFalse);
    expect(next.events.hasListener, isTrue);
    next.events.addError(TimeoutException('offline'));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsNothing);
    expect(find.textContaining('Không thể xác minh phiên'), findsOneWidget);
    next.events.add(AuthState(AuthChangeEvent.tokenRefreshed, next.session));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(next.events.hasListener, isFalse);
  });

  testWidgets(
    'Lỗi mạng mở lại nút và phản hồi muộn không cập nhật màn đã hủy',
    (tester) async {
      await tester.pumpWidget(UniPassApp(auth: auth));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'an@example.com');
      await tester.enterText(fields.last, 'test');
      final submit = find.byType(FilledButton);
      Future<void> start() async {
        auth.pendingLogin = Completer<void>();
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      }

      await start();
      auth.pendingLogin!.completeError(TimeoutException('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('kiểm tra mạng'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await start();
      await tester.pumpWidget(const SizedBox());
      auth.pendingLogin!.completeError(TimeoutException('offline'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Phiên có sẵn mở bốn tab, phiên hết hạn không vào được', (
    tester,
  ) async {
    await auth.signIn('an@example.com', 'testing');
    await tester.pumpWidget(UniPassApp(auth: auth));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsOneWidget);
    auth.session!.expiresAt = 1;
    auth.events.add(AuthState(AuthChangeEvent.tokenRefreshed, auth.session));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsNothing);
    expect(find.text('Đăng xuất'), findsOneWidget);
  });

  test('Phân biệt lỗi gửi thư, giới hạn gửi và lỗi máy chủ chung', () {
    final message = authErrorMessage(
      const AuthException(
        'Error sending confirmation email: internal',
        code: 'unexpected_failure',
        statusCode: '500',
      ),
    );
    expect(message, contains('Không gửi được email'));
    expect(message, isNot(contains('internal')));
    expect(
      authErrorMessage(
        const AuthException('internal', code: 'email_address_not_authorized'),
      ),
      message,
    );
    expect(
      authErrorMessage(
        const AuthException(
          'internal',
          code: 'over_email_send_rate_limit',
          statusCode: '429',
        ),
      ),
      contains('giới hạn gửi email'),
    );
    expect(
      authErrorMessage(const AuthException('internal', statusCode: '500')),
      isNot(message),
    );
  });

  test('Thông báo lỗi không hiển thị chi tiết phản hồi', () {
    expect(
      authErrorMessage(
        const AuthException('internal', code: 'email_not_confirmed'),
      ),
      contains('xác nhận email'),
    );
    expect(
      authErrorMessage(
        const AuthException('internal', code: 'invalid_credentials'),
      ),
      'Email hoặc mật khẩu không đúng.',
    );
    expect(
      authErrorMessage(const AuthException('internal', statusCode: '429')),
      contains('thử lại sau'),
    );
  });
}
