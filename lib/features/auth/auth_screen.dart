import 'package:material_ui/material_ui.dart';

import 'auth_field.dart';
import 'auth_service.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen.login({super.key, required this.auth}) : register = false;
  const AuthScreen.register({super.key, required this.auth}) : register = true;

  final AuthService? auth;
  final bool register;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _email = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  bool _showSignUpHint = false;

  @override
  void dispose() {
    _password.dispose();
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _showSignUpHint = false;
    });
    final errors = _form.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!errors.first.mounted) return;
        Scrollable.ensureVisible(errors.first.context, alignment: 0.25);
      });
      return;
    }
    final auth = widget.auth;
    if (auth == null) {
      _message('Chưa kết nối dịch vụ xác thực.');
      return;
    }
    setState(() => _busy = true);
    final email = _email.text.trim();
    try {
      if (widget.register) {
        final signedIn = await auth.signUp(
          email: email,
          password: _password.text,
          displayName: _name.text.trim(),
        );
        if (!mounted) return;
        Navigator.pop(context, signedIn ? null : email);
      } else {
        await auth.signIn(email, _password.text);
      }
    } catch (error) {
      if (mounted) _message(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _switchScreen() async {
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (widget.register) {
      Navigator.pop(context);
    } else {
      final email = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => AuthScreen.register(auth: widget.auth),
        ),
      );
      if (mounted && email != null) {
        _email.text = email;
        _password.clear();
        setState(() {
          _submitted = false;
          _showSignUpHint = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final register = widget.register;
    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme
            .apply(fontFamily: 'BeVietnamPro'),
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: register
            ? AppBar(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                toolbarHeight: 64,
                leading: BackButton(
                  color: ink,
                  onPressed: _busy ? () {} : _switchScreen,
                ),
                centerTitle: true,
                title: const _Brand(register: true),
              )
            : null,
        body: PopScope(
          canPop: !_busy,
          child: AbsorbPointer(
            absorbing: _busy,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Align(
                        alignment: register
                            ? Alignment.topCenter
                            : Alignment.center,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 448),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            register ? 8 : 32,
                            16,
                            register ? 32 : 24,
                          ),
                          child: _content(register),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(bool register) {
    return Form(
      key: _form,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!register) ...[
            const _Brand(register: false),
            const SizedBox(height: 20),
          ],
          Center(
            child: Image.asset(
              register ? 'assets/auth/register.jpg' : 'assets/auth/login.png',
              width: register ? 240 : 256,
              height: 144,
              fit: register ? BoxFit.cover : BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
          SizedBox(height: register ? 16 : 24),
          Text(
            register ? 'Đăng ký' : 'Đăng nhập',
            style: const TextStyle(
              fontSize: 24,
              height: 32 / 24,
              letterSpacing: -0.36,
              fontWeight: FontWeight.bold,
              color: ink,
            ),
          ),
          const SizedBox(height: 24),
          if (_showSignUpHint) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: mint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Kiểm tra hộp thư đến và thư mục Spam. '
                'Nếu nhận được email xác nhận, hãy mở liên kết rồi đăng nhập.',
                style: TextStyle(color: ink, fontSize: 14, height: 1.4),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (register)
            AuthField(
              label: 'Tên hiển thị',
              controller: _name,
              hint: 'Nguyễn Văn A',
              register: true,
              validator: (value) =>
                  value!.trim().isEmpty ? 'Vui lòng nhập tên hiển thị.' : null,
            ),
          AuthField(
            label: 'Email',
            controller: _email,
            hint: register ? 'email@example.com' : 'ban@example.com',
            register: register,
            email: true,
            validator: (value) {
              final email = value!.trim();
              if (email.isEmpty) return 'Vui lòng nhập email.';
              if (!RegExp(
                r'^[^\s@.]+(?:\.[^\s@.]+)*@(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$',
              ).hasMatch(email)) {
                return 'Email không hợp lệ.';
              }
              return null;
            },
          ),
          AuthField(
            label: 'Mật khẩu',
            hint: register ? 'Nhập mật khẩu' : '••••••••',
            register: register,
            password: true,
            controller: _password,
            onDone: register ? null : _submit,
            validator: (value) =>
                value!.trim().isEmpty ? 'Vui lòng nhập mật khẩu.' : null,
          ),
          if (register)
            AuthField(
              label: 'Nhập lại mật khẩu',
              hint: 'Nhập lại mật khẩu',
              register: true,
              password: true,
              onDone: _submit,
              validator: (value) {
                if (value!.isEmpty) return 'Vui lòng nhập lại mật khẩu.';
                return value == _password.text ? null : 'Mật khẩu không khớp.';
              },
            ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: green,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    register ? 'Tạo tài khoản' : 'Đăng nhập',
                    style: labelStyle.copyWith(color: Colors.white),
                  ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                register ? 'Đã có tài khoản?' : 'Chưa có tài khoản?',
                style: const TextStyle(
                  color: muted,
                  fontSize: 14,
                  letterSpacing: 0,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _switchScreen,
                child: Text(
                  register ? 'Đăng nhập' : 'Đăng ký',
                  style: labelStyle.copyWith(color: green),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.register});
  final bool register;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (register)
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: mint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.menu_book_outlined,
                  color: green,
                  size: 24,
                ),
              ),
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 10,
                  height: 12,
                  decoration: BoxDecoration(
                    color: const Color(0xfffdcf4b),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          )
        else
          Image.asset(
            'assets/auth/logo.png',
            width: 36,
            height: 36,
            excludeFromSemantics: true,
          ),
        SizedBox(width: register ? 8 : 10),
        const Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'UniPass',
              style: TextStyle(
                fontFamily: 'BeVietnamPro',
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
