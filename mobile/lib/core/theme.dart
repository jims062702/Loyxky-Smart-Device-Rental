import 'package:material_ui/material_ui.dart';

/// HULAM KO! design tokens. Deep ink surfaces with soft depth, white primary actions,
/// and the logo's cyan / orange shield as the accent pair (used sparingly).
class LX {
  // Surfaces (darkest → lightest).
  static const ink950 = Color(0xFF0A0B10);
  static const ink900 = Color(0xFF0F1117);
  static const ink850 = Color(0xFF14161D);
  static const ink800 = Color(0xFF1B1E26);
  static const ink700 = Color(0xFF272B35);

  // Brand: the two halves of the logo shield.
  static const brand = Color(0xFF22D3EE); // cyan
  static const brandDeep = Color(0xFF06B6D4);
  static const accent = Color(0xFFFB923C); // orange

  // Status.
  static const sky = Color(0xFF38BDF8);
  static const amber = Color(0xFFFBBF24);
  static const red = Color(0xFFF43F5E);
  static const emerald = Color(0xFF34D399);
  static const fuchsia = Color(0xFFD4D4D8); // TEST tag (neutral on purpose)

  // Text.
  static const text = Color(0xFFFAFAFA);
  static const muted = Color(0xFFA1A1AA);
  static const faint = Color(0xFF71717A);

  static Color get line => Colors.white.withValues(alpha: 0.08);
  static Color get lineStrong => Colors.white.withValues(alpha: 0.14);

  static const brandGradient = LinearGradient(colors: [brand, Color(0xFF60A5FA), accent]);

  static const tabular = [FontFeature.tabularFigures()];

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: Color(0xFFF4F4F5),
      onPrimary: Color(0xFF0A0B10),
      secondary: brand,
      onSecondary: Color(0xFF0A0B10),
      surface: ink850,
      onSurface: text,
      surfaceContainerHighest: ink800,
      error: red,
    );
    final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    // Extend the platform styles (keeps the system font family), only tune size / weight / tracking.
    final t = base.textTheme.apply(bodyColor: text, displayColor: text);
    final textTheme = t.copyWith(
      headlineLarge: t.headlineLarge?.copyWith(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.8, height: 1.15),
      headlineMedium: t.headlineMedium?.copyWith(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: -0.5, height: 1.2),
      titleLarge: t.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: -0.3),
      titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.1),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, height: 1.4, color: muted),
    );
    final f = t.bodyMedium ?? const TextStyle();
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    return base.copyWith(
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: ink950,
      canvasColor: ink950,
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: f.copyWith(fontSize: 18, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: ink850,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: line)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        subtitleTextStyle: f.copyWith(color: muted, fontSize: 12.5, height: 1.35),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.035),
        labelStyle: f.copyWith(color: muted),
        floatingLabelStyle: f.copyWith(color: text),
        hintStyle: f.copyWith(color: faint),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: border(line),
        enabledBorder: border(line),
        focusedBorder: border(brand.withValues(alpha: 0.7), 1.4),
        errorBorder: border(red.withValues(alpha: 0.7)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFF4F4F5),
          foregroundColor: ink950,
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.08),
          disabledForegroundColor: faint,
          minimumSize: const Size(0, 52),
          textStyle: f.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          backgroundColor: Colors.white.withValues(alpha: 0.03),
          side: BorderSide(color: lineStrong),
          minimumSize: const Size(0, 48),
          textStyle: f.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: text,
          textStyle: f.copyWith(fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: muted)),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.04),
        selectedColor: const Color(0xFFF4F4F5),
        side: BorderSide(color: line),
        labelStyle: f.copyWith(fontWeight: FontWeight.w600, fontSize: 13),
        secondaryLabelStyle: f.copyWith(color: ink950, fontWeight: FontWeight.w600, fontSize: 13),
        checkmarkColor: ink950,
        showCheckmark: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ink850,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: f.copyWith(fontSize: 19, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.3),
        contentTextStyle: f.copyWith(fontSize: 14, color: muted, height: 1.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: line)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: ink900,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: Colors.white.withValues(alpha: 0.18),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ink900,
        surfaceTintColor: Colors.transparent,
        height: 68,
        indicatorColor: brand.withValues(alpha: 0.14),
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => f.copyWith(
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? text : faint,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? brand : faint),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: const Color(0xFFF4F4F5),
        foregroundColor: ink950,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: brand),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink800,
        contentTextStyle: f.copyWith(color: text, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: line)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink950 : muted),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? brand : Colors.white.withValues(alpha: 0.08),
        ),
      ),
    );
  }
}
