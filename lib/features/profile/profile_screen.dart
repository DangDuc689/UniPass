import 'package:material_ui/material_ui.dart';

import 'edit_profile_screen.dart';
import 'profile_avatar.dart';
import 'profile_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.service,
    required this.onTab,
    required this.onSignOut,
    required this.onEditing,
  });
  final ProfileService? service;
  final ValueChanged<int> onTab;
  final VoidCallback? onSignOut;
  final ValueChanged<bool> onEditing;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<StudentProfile>? _request = widget.service?.read();
  StudentProfile? _editing;

  void _close(StudentProfile? saved) {
    setState(() {
      _editing = null;
      if (saved != null) _request = Future.value(saved);
    });
    widget.onEditing(false);
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu thay đổi hồ sơ'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _card(Widget child) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xffe3e9e6)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  Widget _identity(StudentProfile data) => _card(
    Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          ProfileAvatar(data.photo),
          if (data.path != null && data.photo == null)
            TextButton(onPressed: _refresh, child: const Text('Tải lại ảnh')),
          const SizedBox(height: 16),
          Text(
            data.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            data.school.isEmpty ? 'Chưa cập nhật trường' : data.school,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xff005142)),
          ),
          const SizedBox(height: 4),
          Text(
            data.email,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xff3e4945)),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () {
              setState(() => _editing = data);
              widget.onEditing(true);
            },
            style: FilledButton.styleFrom(
              backgroundColor: mint,
              foregroundColor: const Color(0xff005142),
              minimumSize: const Size(double.infinity, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text(
              'Chỉnh sửa hồ sơ',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );

  void _refresh() {
    setState(() {
      _request = widget.service?.read();
    });
  }

  Widget _row(String label, IconData icon, int? tab) {
    final color = tab == null
        ? const Color(0xffba1a1a)
        : const Color(0xff005142);
    return ListTile(
      minTileHeight: 50,
      leading: Icon(icon, size: 22, color: color),
      minLeadingWidth: 22,
      horizontalTitleGap: 12,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: tab == null ? color : ink,
        ),
      ),
      trailing: tab == null ? null : const Icon(Icons.chevron_right, size: 20),
      onTap: tab == null ? widget.onSignOut : () => widget.onTab(tab),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.service == null) {
      return const Center(child: Text('Hồ sơ cá nhân'));
    }
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'BeVietnamPro',
          bodyColor: ink,
        ),
      ),
      child: _editing != null
          ? EditProfileScreen(
              profile: _editing!,
              service: widget.service!,
              onClose: _close,
            )
          : Material(
              color: Colors.white,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            'assets/auth/logo.png',
                            width: 26,
                            height: 26,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: 'Uni',
                                children: [
                                  TextSpan(
                                    text: 'Pass',
                                    style: TextStyle(color: teal),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: teal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              minimumSize: const Size(0, 36),
                            ),
                            onPressed: () => widget.onTab(1),
                            child: const Text('+ Đăng tin'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Hồ sơ',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FutureBuilder<StudentProfile>(
                        future: _request,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Column(
                              children: [
                                const Text(
                                  'Không thể tải hồ sơ. Vui lòng kiểm tra kết nối.',
                                ),
                                TextButton(
                                  onPressed: _refresh,
                                  child: const Text('Thử lại'),
                                ),
                              ],
                            );
                          }
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return _identity(snapshot.requireData);
                        },
                      ),
                      const SizedBox(height: 24),
                      _card(
                        Column(
                          children: [
                            _row('Tin của tôi', Icons.sell_outlined, 1),
                            const Divider(height: 1, color: Color(0xffe3e9e6)),
                            _row('Tin nhắn', Icons.chat_bubble_outline, 2),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      _card(_row('Đăng xuất', Icons.logout, null)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
