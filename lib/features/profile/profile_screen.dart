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
    required this.onTab,
    required this.onSignOut,
    required this.onEditing,
  });
  final ProfileService? service;
  final SavedController? saved;
  final ValueChanged<int> onTab;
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
                              _row(
                                'Tin của tôi',
                                Icons.sell_outlined,
                                () => widget.onTab(1),
                              ),
                              if (widget.saved != null) ...[
                                const Divider(
                                  height: 1,
                                  color: Color(0xffe3e9e6),
                                ),
                                _row(
                                  'Tin đã lưu',
                                  Icons.favorite_border,
                                  _openSaved,
                                ),
                              ],
                              const Divider(
                                height: 1,
                                color: Color(0xffe3e9e6),
                              ),
                              _row(
                                'Tin nhắn',
                                Icons.chat_bubble_outline,
                                () => widget.onTab(2),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (widget.saved != null) ...[
                          _card(
                            PersonalStats(
                              request: _stats,
                              onRetry: _refreshStats,
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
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
