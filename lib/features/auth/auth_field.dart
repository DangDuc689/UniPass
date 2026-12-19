import 'package:material_ui/material_ui.dart';

const ink = Color(0xff05201b);
const green = Color(0xff006b58);
const mint = Color(0xffddfaf2);
const muted = Color(0xff3e4945);
const labelStyle = TextStyle(
  fontFamily: 'BeVietnamPro',
  color: ink,
  fontSize: 14,
  height: 20 / 14,
  letterSpacing: 0,
  fontWeight: FontWeight.w600,
);

class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.hint,
    required this.register,
    required this.validator,
    this.email = false,
    this.password = false,
    this.controller,
    this.onDone,
  });
  final String label;
  final String hint;
  final bool register;
  final bool email;
  final bool password;
  final FormFieldValidator<String> validator;
  final TextEditingController? controller;
  final VoidCallback? onDone;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderSide: const BorderSide(color: Color(0xffbec9c4)),
      borderRadius: BorderRadius.circular(12),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: labelStyle),
          SizedBox(height: widget.register ? 6 : 4),
          Semantics(
            label: widget.label,
            child: TextFormField(
              controller: widget.controller,
              validator: widget.validator,
              keyboardType: widget.email
                  ? TextInputType.emailAddress
                  : widget.password
                  ? TextInputType.visiblePassword
                  : TextInputType.name,
              textInputAction: widget.onDone == null
                  ? TextInputAction.next
                  : TextInputAction.done,
              onFieldSubmitted: widget.onDone == null
                  ? null
                  : (_) => widget.onDone!(),
              obscureText: widget.password && !_visible,
              autocorrect: false,
              enableSuggestions: !widget.password,
              cursorColor: green,
              style: const TextStyle(
                fontSize: 14,
                letterSpacing: 0,
                height: 1.5,
                color: ink,
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(
                  color: Color(0xff6e7975),
                  fontSize: 14,
                  letterSpacing: 0,
                ),
                filled: true,
                fillColor: mint,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 13.5,
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: const BorderSide(color: green, width: 2),
                ),
                errorMaxLines: 3,
                suffixIcon: widget.password
                    ? IconButton(
                        padding: EdgeInsets.only(
                          right: widget.register ? 8 : 4,
                        ),
                        tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                        icon: Icon(
                          _visible == widget.register
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: muted,
                          size: widget.register ? 24 : 20,
                        ),
                        onPressed: () => setState(() => _visible = !_visible),
                      )
                    : null,
              ),
            ),
          ),
          if (widget.email && widget.register)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Bạn có thể dùng email cá nhân.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: muted,
                  letterSpacing: 0,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
