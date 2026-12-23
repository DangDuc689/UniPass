import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/unipass_app.dart';
import 'features/auth/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      !key.startsWith('sb_publishable_')) {
    runApp(
      const UniPassApp(
        configError: 'Kiểm tra SUPABASE_URL và SUPABASE_PUBLISHABLE_KEY trong --dart-define.',
      ),
    );
    return;
  }

  try {
    final supabase = await Supabase.initialize(
      url: url,
      publishableKey: key,
      debug: false,
    );
    runApp(UniPassApp(auth: AuthService(supabase.client.auth)));
  } catch (_) {
    runApp(
      const UniPassApp(
        configError: 'Không thể khởi tạo Supabase. Vui lòng mở lại ứng dụng.',
      ),
    );
  }
}
