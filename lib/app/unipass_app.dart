import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_service.dart';
import 'auth_gate.dart';

class UniPassApp extends StatelessWidget {
  const UniPassApp({super.key, this.auth, this.configError});
  final AuthService? auth;
  final String? configError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UniPass',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006B58)),
      ),
      home: AuthGate(auth: auth, configError: configError),
    );
  }
}
