import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'profile_avatar.dart';
import 'profile_service.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.profile,
    required this.service,
    required this.onClose,
    this.pick = pickAvatar,
  });
  final StudentProfile profile;
  final ProfileService service;
  final ValueChanged<StudentProfile?> onClose;
  final Future<Uint8List?> Function() pick;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _school = TextEditingController(text: widget.profile.school);
  Uint8List? _photo;
  bool _saving = false;
  bool _picking = false;
  String? _error;
  DialogRoute<bool>? _exitDialog;

  // Nút quay lại và Back Android cùng kiểm tra bản nháp trước khi đóng.
  Future<void> _exit() async {
    if (_saving || _picking || _exitDialog != null) return;
    final changed =
        _name.text != widget.profile.name ||
        _school.text != widget.profile.school ||
        _photo != null;
    if (changed) {
      final dialogRoute = DialogRoute<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Bỏ thay đổi?'),
          content: const Text('Nếu thoát, bạn sẽ mất các thay đổi chưa lưu.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Tiếp tục chỉnh sửa'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Bỏ thay đổi'),
            ),
          ],
        ),
      );
      _exitDialog = dialogRoute;
      final discard = await Navigator.of(context).push(dialogRoute);
      _exitDialog = null;
      if (!mounted || discard != true) return;
    }
    widget.onClose(null);
  }

  @override
  void dispose() {
    // Khi mất quyền, chỉ gỡ đúng popup của màn sửa sau khi Flutter dựng xong màn mới.
    final dialog = _exitDialog;
    if (dialog != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (dialog.isActive) dialog.navigator?.removeRoute(dialog);
      });
    }
    _name.dispose();
    _school.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final bytes = await widget.pick();
      if (mounted && bytes != null) _photo = bytes;
    } on FormatException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Không thể đọc ảnh. Hãy chọn ảnh khác.';
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.service.save(
        widget.profile,
        _name.text.trim(),
        _school.text.trim(),
        _photo,
      );
      if (mounted) widget.onClose(saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Không thể lưu hồ sơ. Kiểm tra kết nối và thử lại.';
        });
      }
    }
  }

  Widget _field(String label, TextEditingController? controller, int limit) {
    final email = controller == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Color(0xff3e4945)),
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          initialValue: email ? widget.profile.email : null,
          readOnly: email || _saving,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: TextInputType.name,
          style: TextStyle(
            fontSize: 14,
            color: email ? const Color(0xff3e4945) : ink,
          ),
          validator: email
              ? null
              : (value) {
                  final text = value?.trim() ?? '';
                  if (controller == _name && text.isEmpty) {
                    return 'Vui lòng nhập ${label.toLowerCase()}.';
                  }
                  if (text.runes.length > limit) return 'Tối đa $limit ký tự.';
                  return null;
                },
          decoration: InputDecoration(
            hintText: controller == _school ? 'Không bắt buộc' : null,
            filled: true,
            fillColor: email ? const Color(0xffd6f5ed) : mint,
            suffixIcon: email ? const Icon(Icons.lock_outline, size: 18) : null,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xffbec9c4)),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _picking;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _exit();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: ink,
          leading: BackButton(onPressed: _exit),
          titleSpacing: 0,
          title: const Text(
            'Chỉnh sửa hồ sơ',
            style: TextStyle(
              fontFamily: 'BeVietnamPro',
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 48),
                      child: Form(
                        key: _form,
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: busy ? null : _choose,
                              child: ProfileAvatar(
                                _photo ?? widget.profile.photo,
                                edit: true,
                              ),
                            ),
                            TextButton(
                              onPressed: busy ? null : _choose,
                              child: const Text(
                                'Đổi ảnh đại diện',
                                style: TextStyle(
                                  color: Color(0xff005142),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _field('Tên hiển thị', _name, 80),
                            _field('Trường', _school, 120),
                            _field('Email', null, 0),
                            const Spacer(),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                              ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: teal,
                                minimumSize: const Size(double.infinity, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: busy ? null : _save,
                              child: Text(
                                _saving ? 'Đang lưu…' : 'Lưu thay đổi',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
