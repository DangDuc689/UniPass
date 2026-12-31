import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_service.dart';

class ProfileGate extends StatefulWidget {
  const ProfileGate({
    super.key,
    required this.auth,
    required this.session,
    required this.student,
    required this.adminBuilder,
    required this.onSignOut,
  });

  final AuthService auth;
  final Session session;
  final Widget student;
  final WidgetBuilder adminBuilder;
  final VoidCallback onSignOut;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> with WidgetsBindingObserver {
  // Giữ trạng thái tab sinh viên trong cùng phiên khi kiểm tra lại quyền lúc quay lại app.
  final PageStorageBucket _studentBucket = PageStorageBucket();
  Future<Map<String, dynamic>?>? _request;
  Timer? _expiry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _request = _readProfile();

    // Nếu làm mới token thất bại, không giữ màn hình cũ quá hạn phiên.
    final expiresAt = widget.session.expiresAt;
    if (expiresAt != null) {
      final end = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
      _expiry = Timer(end.difference(DateTime.now()), () {
        if (mounted) setState(() {});
      });
    }
  }

  Future<Map<String, dynamic>?> _readProfile() =>
      widget.auth.readAccess(widget.session.user.id);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quyền có thể đã đổi khi người dùng rời ứng dụng.
    // Bỏ kết quả cũ trước khi đọc lại, kể cả khi yêu cầu cũ chưa xong.
    setState(() {
      _request = state == AppLifecycleState.resumed ? _readProfile() : null;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    super.dispose();
  }

  // Mở thư viện ảnh làm app tạm rời foreground. Giữ bản nháp nhưng
  // che và vô hiệu hóa màn hình cho tới khi xác minh lại quyền.
  Widget _student({Widget? cover}) => Stack(
    children: [
      Offstage(
        offstage: cover != null,
        child: ExcludeFocus(
          excluding: cover != null,
          child: PageStorage(bucket: _studentBucket, child: widget.student),
        ),
      ),
      ?cover,
    ],
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _request,
      builder: (context, snapshot) {
        if (widget.session.isExpired) {
          return _notice(
            'Phiên đã hết hạn. Vui lòng đăng nhập lại.',
            retry: false,
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          const loading = Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
          final previous = snapshot.data;
          if (previous?['role'] == 'student' &&
              previous?['is_locked'] == false) {
            return _student(cover: loading);
          }
          return loading;
        }
        if (snapshot.hasError) {
          return _notice(
            'Không thể kiểm tra quyền. Kiểm tra kết nối và thử lại.',
          );
        }
        final profile = snapshot.data;
        if (profile == null) return _notice('Không tìm thấy hồ sơ tài khoản.');
        if (profile['is_locked'] == true) {
          return _notice(
            'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
          );
        }
        // Thiếu trạng thái khóa hoặc role lạ đều không được vào ứng dụng.
        if (profile['is_locked'] != false) {
          return _notice('Trạng thái tài khoản không hợp lệ.');
        }
        switch (profile['role']) {
          case 'student':
            return _student();
          case 'admin':
            return widget.adminBuilder(context);
          default:
            return _notice('Vai trò không hợp lệ.');
        }
      },
    );
  }

  Widget _notice(
    String message, {
    String title = 'UniPass',
    bool retry = true,
  }) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                if (retry)
                  FilledButton(
                    onPressed: () => setState(() {
                      _request = _readProfile();
                    }),
                    child: const Text('Thử lại'),
                  ),
                TextButton(
                  onPressed: widget.onSignOut,
                  child: const Text('Đăng xuất'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
