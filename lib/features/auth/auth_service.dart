import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService(this._auth);

  final GoTrueClient _auth;

  Session? get session => _auth.currentSession;
  Stream<AuthState> get changes => _auth.onAuthStateChange;

  Future<Map<String, dynamic>?> readAccess(String userId) async {
    // Chỉ tin hai cột do database quản lý. Metadata đăng ký do client tự nhập.
    return Supabase.instance.client
        .from('profiles')
        .select('role, is_locked')
        .eq('id', userId)
        .maybeSingle()
        .timeout(const Duration(seconds: 12));
  }

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithPassword(email: email, password: password);
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        data: {'display_name': displayName},
      );
      return response.session != null;
    } on AuthException catch (error) {
      // Match the no-session response even when Auth explicitly reports a duplicate.
      if (error.code == 'user_already_exists' || error.code == 'email_exists') {
        return false;
      }
      rethrow;
    }
  }

  Future<void> signOut() => _auth.signOut(scope: SignOutScope.local);
}

String authErrorMessage(Object error) {
  if (error is AuthRetryableFetchException ||
      error is SocketException ||
      error is TimeoutException) {
    return 'Không thể kết nối. Vui lòng kiểm tra mạng và thử lại.';
  }
  if (error is AuthException) {
    if (error.statusCode == '429') {
      return 'Quá nhiều yêu cầu. Vui lòng thử lại sau.';
    }
    return switch (error.code) {
      'invalid_credentials' => 'Email hoặc mật khẩu không đúng.',
      'email_not_confirmed' => 'Vui lòng xác nhận email trước khi đăng nhập.',
      'email_address_invalid' => 'Email không hợp lệ.',
      'weak_password' => 'Mật khẩu quá yếu. Vui lòng chọn mật khẩu mạnh hơn.',
      'signup_disabled' => 'Đăng ký đang tạm đóng.',
      'user_banned' => 'Tài khoản đã bị khóa.',
      _ => 'Không thể xác thực. Vui lòng thử lại.',
    };
  }
  return 'Không thể hoàn tất yêu cầu. Vui lòng thử lại.';
}
