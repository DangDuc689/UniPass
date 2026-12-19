import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_screen.dart';

class UniPassApp extends StatelessWidget {
  const UniPassApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UniPass',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006B58)),
      ),
      home: const AuthScreen.login(),
    );
  }
}
