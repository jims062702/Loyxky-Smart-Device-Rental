import 'package:material_ui/material_ui.dart';

/// HULAM KO! design tokens: the same system as the web admin (web/tailwind.config.js, web/src/index.css).
/// Neutral zinc surfaces, Inter, one white primary action per view, and the logo's teal only for small
/// accents (focus, links, live state). Status colours mean status and nothing else.
class LX {
  // Surfaces (darkest → lightest), zinc with no blue tint.
  static const ink950 = Color(0xFF09090B); // page
  static const ink900 = Color(0xFF0D0D10); // insets, sheets
  static const ink850 = Color(0xFF111114); // cards, dialogs
  static const ink800 = Color(0xFF18181B); // raised, menus
  static const ink700 = Color(0xFF27272A);
  static const ink600 = Color(0xFF3F3F46);

  // Brand teal (web brand-400 / brand-300).
  static const brand = Color(0xFF2DD4BF);
  static const brandSoft = Color(0xFF5EEAD4);

  // Status (Tailwind 400s, as on the web).
  static const sky = Color(0xFF38BDF8); // active
  static const emerald = Color(0xFF34D399); // available, paid
  static const amber = Color(0xFFFBBF24); // paused, utang, warnings
  static const red = Color(0xFFF87171); // locked, time's up, destructive
  static const redStrong = Color(0xFFEF4444);

  // Text (zinc).
  static const text = Color(0xFFF4F4F5); // zinc-100
  static const soft = Color(0xFFD4D4D8); // zinc-300
  static const muted = Color(0xFFA1A1AA); // zinc-400
  static const faint = Color(0xFF71717A); // zinc-500
  static const ghost = Color(0xFF52525B); // zinc-600

  static Color get line => Colors.white.withValues(alpha: 0.07);
  static Color get lineStrong => Colors.white.withValues(alpha: 0.12);
  static Color get fill => Colors.white.withValues(alpha: 0.04);
  static Color get inset => Colors.black.withValues(alpha: 0.30);

  static const font = 'Inter';
  static const tabular = [FontFeature.tabularFigures()];

  /// Corner radii: controls, cards, sheets.
  static const rControl = 12.0;
  static const rCard = 16.0;
  static const rSheet = 22.0;

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: Color(0xFFF4F4F5),
      onPrimary: ink950,
      secondary: brand,
      onSecondary: ink950,
      surface: ink850,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerHighest: ink800,
      outline: Color(0x1FFFFFFF),
      outlineVariant: Color(0x12FFFFFF),
      error: red,
    );
    final base = ThemeData(useMaterial3: true, brightness: Brightness.dark, fontFamily: font);
    // Derived from the base theme, so every style keeps the Inter family.
    final t = base.textTheme.apply(bodyColor: text, displayColor: text);
    final textTheme = t.copyWith(
      headlineLarge: t.headlineLarge?.copyWith(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.9, height: 1.15),
      headlineMedium: t.headlineMedium?.copyWith(fontSize: 26, fontWeight: FontWeight.w600, letterSpacing: -0.7, height: 1.15),
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 21, fontWeight: FontWeight.w600, letterSpacing: -0.4, height: 1.2),
      titleLarge: t.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3),
      titleMedium: t.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.15),
      titleSmall: t.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.1),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 1.45, letterSpacing: -0.1),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45, letterSpacing: -0.05),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, height: 1.4, color: muted),
      labelLarge: t.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.05),
    );
    final f = textTheme.bodyMedium ?? const TextStyle();
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(rControl), borderSide: BorderSide(color: c, width: w));
    final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(rControl));
    return base.copyWith(
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: ink950,
      canvasColor: ink950,
      splashFactory: InkRipple.splashFactory,
      highlightColor: Colors.white.withValues(alpha: 0.03),
      splashColor: Colors.white.withValues(alpha: 0.05),
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: f.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: ink850,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rCard), side: BorderSide(color: line)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        titleTextStyle: f.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: text),
        subtitleTextStyle: f.copyWith(color: faint, fontSize: 12.5, height: 1.35),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inset,
        labelStyle: f.copyWith(color: muted),
        floatingLabelStyle: f.copyWith(color: soft),
        hintStyle: f.copyWith(color: ghost),
        prefixIconColor: faint,
        suffixIconColor: faint,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        border: border(Colors.white.withValues(alpha: 0.08)),
        enabledBorder: border(Colors.white.withValues(alpha: 0.08)),
        focusedBorder: border(brand.withValues(alpha: 0.55), 1.2),
        errorBorder: border(red.withValues(alpha: 0.6)),
        focusedErrorBorder: border(red.withValues(alpha: 0.8), 1.2),
        errorStyle: f.copyWith(color: red, fontSize: 12),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: brand,
        selectionColor: brand.withValues(alpha: 0.3),
        selectionHandleColor: brand,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFF4F4F5),
          foregroundColor: ink950,
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.06),
          disabledForegroundColor: ghost,
          minimumSize: const Size(0, 46),
          elevation: 0,
          textStyle: f.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
          shape: controlShape,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          backgroundColor: fill,
          disabledForegroundColor: ghost,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.09)),
          minimumSize: const Size(0, 46),
          textStyle: f.copyWith(fontSize: 14.5, fontWeight: FontWeight.w500, letterSpacing: -0.1),
          shape: controlShape,
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: soft,
          minimumSize: const Size(0, 40),
          textStyle: f.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: muted)),
      chipTheme: ChipThemeData(
        backgroundColor: fill,
        selectedColor: const Color(0xFFF4F4F5),
        disabledColor: fill,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        labelStyle: f.copyWith(fontWeight: FontWeight.w500, fontSize: 13.5, color: soft, fontFeatures: tabular),
        secondaryLabelStyle: f.copyWith(color: ink950, fontWeight: FontWeight.w600, fontSize: 13.5),
        checkmarkColor: ink950,
        showCheckmark: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ink850,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: f.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.2),
        contentTextStyle: f.copyWith(fontSize: 14, color: muted, height: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: line)),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: ink900,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: Colors.white.withValues(alpha: 0.16),
        dragHandleSize: const Size(36, 4),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(rSheet)),
          side: BorderSide(color: line),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ink950,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: Colors.transparent,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => f.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0,
            color: s.contains(WidgetState.selected) ? text : faint,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? text : faint),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: ink800,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black,
        textStyle: f.copyWith(fontSize: 14, color: text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rControl), side: BorderSide(color: lineStrong)),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(ink800),
          surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rControl), side: BorderSide(color: lineStrong)),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: const Color(0xFFF4F4F5),
        foregroundColor: ink950,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: brand,
        linearTrackColor: Colors.white.withValues(alpha: 0.06),
        circularTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink800,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        contentTextStyle: f.copyWith(color: text, fontSize: 13.5, height: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rControl), side: BorderSide(color: lineStrong)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink950 : muted),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? brand : Colors.white.withValues(alpha: 0.08),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? brand : Colors.transparent),
        checkColor: WidgetStateProperty.all(ink950),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: ink700, borderRadius: BorderRadius.circular(8)),
        textStyle: f.copyWith(fontSize: 12, color: text),
      ),
    );
  }
}
