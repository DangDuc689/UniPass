import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unipass/app/auth_gate.dart';
import 'package:unipass/app/student_shell.dart';
import 'package:unipass/app/unipass_app.dart';
import 'package:unipass/features/auth/auth_service.dart';

class _DuplicateEmailClient extends Fake implements GoTrueClient {
  _DuplicateEmailClient(this.code);
  final String code;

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

  test('Email trùng được xử lý như đăng ký chưa có phiên', () async {
    for (final code in ['email_exists', 'user_already_exists']) {
      final service = AuthService(_DuplicateEmailClient(code));
      final signedIn = await service.signUp(
        email: 'an@example.com',
        password: 'test',
        displayName: 'An',
      );
      expect(signedIn, isFalse);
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
    expect(find.text('an@example.com'), findsOneWidget);
    expect(find.byType(StudentShell), findsNothing);
    await tester.enterText(fields.last, 'testing');
    await tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byType(StudentShell), findsOneWidget);
    expect(CurrentUser.idOf(tester.element(find.byType(StudentShell))), 'test');
    await tap(find.byTooltip('Đăng xuất'));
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
