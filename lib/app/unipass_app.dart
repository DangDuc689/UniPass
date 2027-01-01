import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_service.dart';
import 'auth_gate.dart';
import 'listing_link_listener.dart';

class UniPassApp extends StatelessWidget {
  const UniPassApp({super.key, this.auth, this.configError, this.linkInbox});
  final AuthService? auth;
  final String? configError;
  final ListingLinkInbox? linkInbox;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UniPass',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006B58)),
      ),
      home: AuthGate(
        auth: auth,
        configError: configError,
        linkInbox: linkInbox,
      ),
    );
  }
}
