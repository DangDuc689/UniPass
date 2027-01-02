import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../explore/data/listing_explore_repository.dart';
import '../listings/data/supabase_listing_repository.dart';
import 'edit_profile_screen.dart';
import 'personal_stats.dart';
import 'profile_avatar.dart';
import 'profile_service.dart';
import 'saved_controller.dart';
import 'saved_listings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.saved,
    required this.service,
    this.notificationBell,
    required this.onSignOut,
    required this.onEditing,
  });
  final ProfileService? service;
  final SavedController? saved;
  final Widget? notificationBell;
  final VoidCallback? onSignOut;
  final ValueChanged<bool> onEditing;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<StudentProfile>? _request = widget.service?.read();
  late Future<Map<String, dynamic>?> _stats = _readStats();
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
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xffcdded9)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  Widget _identity(StudentProfile data) => _card(
    Column(
      children: [
        Stack(
          alignment: Alignment.topCenter,
          children: [
            const ColoredBox(
              color: Color(0xffc4f5e8),
              child: SizedBox(width: double.infinity, height: 58),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: ProfileAvatar(data.photo),
            ),
          ],
        ),
        if (data.path != null && data.photo == null)
          TextButton(onPressed: _refresh, child: const Text('Tải lại ảnh')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Column(
            children: [
              Text(
                data.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                data.email,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xff515c59)),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.school_outlined, size: 18, color: teal),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      data.school.isEmpty
                          ? 'Chưa cập nhật trường'
                          : data.school,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xff515c59),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => _editing = data);
                  widget.onEditing(true);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: teal,
                  side: const BorderSide(color: teal),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 36),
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
      ],
    ),
  );

  void _refresh() {
    setState(() {
      _request = widget.service?.read();
    });
  }

  Future<void> _openSaved() async {
    final controller = widget.saved!;
    final client = Supabase.instance.client;
    final listings = SupabaseListingRepository.forClient(
      client,
      ownerId: controller.service.userId,
    );
    controller.refresh();
    await controller.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SavedListingsScreen(
          controller: controller,
          repository: ListingExploreRepository(listings, client: client),
        ),
      ),
    );
    if (mounted) await _refreshStats();
  }

  Future<Map<String, dynamic>?> _readStats() async {
    try {
      return await widget.saved!.service.stats();
    } catch (_) {
      // Khối thống kê có nút thử lại riêng khi mất kết nối.
      return null;
    }
  }

  Future<void> _refreshStats() async {
    if (widget.saved == null) return;
    setState(() {
      _stats = _readStats();
    });
    await _stats;
  }

  Widget _row(
    String label,
    IconData icon,
    VoidCallback? onTap, {
    bool signOut = false,
  }) {
    final color = signOut ? const Color(0xffba1a1a) : const Color(0xff005142);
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
          color: signOut ? color : ink,
        ),
      ),
      trailing: signOut ? null : const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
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
                  child: RefreshIndicator(
                    onRefresh: _refreshStats,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Hồ sơ',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            ?widget.notificationBell,
                          ],
                        ),
                        const SizedBox(height: 10),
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
                        if (widget.saved != null) ...[
                          const SizedBox(height: 16),
                          const Text(
                            'Thống kê cá nhân',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _card(
                            PersonalStats(
                              request: _stats,
                              onRetry: _refreshStats,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _card(
                            _row(
                              'Tin đã lưu',
                              Icons.favorite_border,
                              _openSaved,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _card(
                          _row(
                            'Đăng xuất',
                            Icons.logout,
                            widget.onSignOut,
                            signOut: true,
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
