import 'package:material_ui/material_ui.dart';

// UniPass Campus Marketplace trên Stitch.
const evergreen = Color(0xFF006B58);
const ink = Color(0xFF142E29);
const mint = Color(0xFFE6F4F0);
const muted = Color(0xFF586E68);
const fieldColor = Color(0xFFF2F6F5);

ThemeData categoryTheme() => ThemeData(
  fontFamily: 'Be Vietnam Pro',
  scaffoldBackgroundColor: Colors.white,
  colorScheme: ColorScheme.fromSeed(seedColor: evergreen).copyWith(
    primary: evergreen,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
  ),
  dividerColor: const Color(0xFFE4ECE9),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: fieldColor,
    border: OutlineInputBorder(
      borderSide: BorderSide.none,
      borderRadius: BorderRadius.circular(14),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  ),
);
