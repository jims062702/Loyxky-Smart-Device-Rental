import 'package:material_ui/material_ui.dart';

class LX {
  static const ink950 = Color(0xFF060A14);
  static const ink900 = Color(0xFF0B1220);
  static const ink850 = Color(0xFF0F1729);
  static const ink800 = Color(0xFF141E33);
  static const ink700 = Color(0xFF1E2A44);
  static const brand = Color(0xFF2DD4BF);
  static const brandDeep = Color(0xFF14B8A6);
  static const sky = Color(0xFF0EA5E9);
  static const amber = Color(0xFFFBBF24);
  static const red = Color(0xFFEF4444);
  static const emerald = Color(0xFF34D399);
  static const fuchsia = Color(0xFFE879F9);
  static const muted = Color(0xFF94A3B8);
  static const faint = Color(0xFF64748B);

  static const brandGradient = LinearGradient(colors: [brand, sky]);

  static ThemeData theme() {
    final scheme = const ColorScheme.dark(
      primary: brand,
      onPrimary: ink950,
      secondary: sky,
      surface: ink850,
      onSurface: Colors.white,
      error: red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: ink950,
      appBarTheme: const AppBarTheme(backgroundColor: ink950, elevation: 0, centerTitle: false),
      cardTheme: CardThemeData(
        color: ink850,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ink900,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: brand),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brand,
          foregroundColor: ink950,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ink900,
        indicatorColor: brand.withValues(alpha: 0.18),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: ink800),
    );
  }
}
