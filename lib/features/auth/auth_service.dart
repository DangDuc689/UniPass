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
    // Khi chưa cấu hình trang riêng, giữ địa chỉ mặc định của Supabase.
    const redirect = String.fromEnvironment('EMAIL_CONFIRMATION_URL');
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: redirect.isEmpty ? null : redirect,
        data: {'display_name': displayName},
      );
      return response.session != null;
    } on AuthException catch (error) {
      // Dùng cùng phản hồi với đăng ký chờ xác nhận để không lộ email đã có.
      if (error.code == 'user_already_exists' ||
          error.code == 'email_exists' ||
          error.message.toLowerCase() == 'user already registered') {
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
    if (error.code == 'over_email_send_rate_limit') {
      return 'Đã đạt giới hạn gửi email. Vui lòng chờ rồi thử lại sau.';
    }
    if (error.statusCode == '429') {
      return 'Quá nhiều yêu cầu. Vui lòng thử lại sau.';
    }
    // Lỗi 500 chung có thể do nguyên nhân khác. Không hiển thị lỗi SMTP gốc.
    if (error.code == 'email_address_not_authorized' ||
        error.message.toLowerCase().contains(
          'error sending confirmation email',
        )) {
      return 'Không gửi được email xác nhận. Vui lòng thử lại sau. '
          'Nếu vẫn gặp lỗi, hãy báo cho nhóm UniPass.';
    }
    return switch (error.code) {
      'invalid_credentials' => 'Email hoặc mật khẩu không đúng.',
      'email_not_confirmed' =>
        'Bạn cần xác nhận email trước khi đăng nhập. '
            'Hãy kiểm tra cả thư mục Spam.',
      'email_address_invalid' => 'Email không hợp lệ.',
      'weak_password' => 'Mật khẩu quá yếu. Vui lòng chọn mật khẩu mạnh hơn.',
      'signup_disabled' => 'Đăng ký đang tạm đóng.',
      'user_banned' => 'Tài khoản đã bị khóa.',
      _ => 'Không thể xác thực. Vui lòng thử lại.',
    };
  }
  return 'Không thể hoàn tất yêu cầu. Vui lòng thử lại.';
}
