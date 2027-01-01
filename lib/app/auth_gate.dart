import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/admin/admin_screen.dart';
import '../features/admin/data/admin_repository.dart';
import '../features/admin/data/supabase_admin_repository.dart';
import '../features/auth/auth_screen.dart';
import '../features/auth/auth_service.dart';
import '../features/explore/data/explore_repository.dart';
import 'listing_link_listener.dart';
import 'profile_gate.dart';
import 'student_shell.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.auth,
    this.configError,
    this.adminRepository,
    this.linkInbox,
    this.linkRepository,
  });
  final AuthService? auth;
  final String? configError;
  final AdminRepository? adminRepository;

  /// Đường dẫn bài đăng mở từ bên ngoài, chờ xử lý sau khi đăng nhập.
  final ListingLinkInbox? linkInbox;
  final ExploreRepository? linkRepository;

  @override
  Widget build(BuildContext context) {
    final service = auth;
    if (configError != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(configError!, textAlign: TextAlign.center),
            ),
          ),
        ),
      );
    }
    if (service == null) return const AuthScreen.login(auth: null);

    return StreamBuilder<AuthState>(
      stream: service.changes,
      builder: (context, snapshot) {
        Future<void> signOut() async {
          final confirmed = await _confirmSignOut(context);
          if (!confirmed || !context.mounted || service.session == null) return;
          final messenger = ScaffoldMessenger.of(context);
          messenger.clearSnackBars();
          try {
            await service.signOut();
          } catch (_) {
            if (messenger.mounted) {
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    service.session == null
                        ? 'Đã thoát trên thiết bị. Không thể xác nhận đăng xuất với máy chủ.'
                        : 'Không thể đăng xuất. Vui lòng thử lại.',
                  ),
                ),
              );
            }
          }
        }

        final session = service.session;
        if (session == null) return AuthScreen.login(auth: service);
        if (!session.isExpired && !snapshot.hasError) {
          return ProfileGate(
            key: ObjectKey(session),
            auth: service,
            session: session,
            onSignOut: signOut,
            adminBuilder: (_) => ListingLinkListener(
              inbox: linkInbox,
              canOpenListing: false,
              child: AdminScreen(
                repository:
                    adminRepository ??
                    SupabaseAdminRepository(Supabase.instance.client),
                onSignOut: signOut,
              ),
            ),
            student: CurrentUser(
              key: ValueKey(session.user.id),
              id: session.user.id,
              child: ListingLinkListener(
                inbox: linkInbox,
                repository: linkRepository,
                child: StudentShell(
                  onSignOut: signOut,
                  userId: session.user.id,
                ),
              ),
            ),
          );
        }
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Không thể xác minh phiên. Vui lòng đăng nhập lại.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: signOut,
                    child: const Text('Đăng xuất'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Đăng xuất?'),
          content: const Text(
            'Bạn có chắc muốn đăng xuất khỏi tài khoản trên thiết bị này?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              child: const Text('Đăng xuất'),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }
}

/// Available to the signed-in tabs without passing the session or its tokens.
class CurrentUser extends InheritedWidget {
  const CurrentUser({super.key, required this.id, required super.child});

  final String id;

  static String? idOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CurrentUser>()?.id;

  @override
  bool updateShouldNotify(CurrentUser oldWidget) => id != oldWidget.id;
}
