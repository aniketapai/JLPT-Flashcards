import 'package:material_ui/material_ui.dart';

/// Colours from the web app, kept as a theme extension so widgets can read them.
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color bg, fg, muted, line, card, good, bad, hl;
  const Palette({
    required this.bg,
    required this.fg,
    required this.muted,
    required this.line,
    required this.card,
    required this.good,
    required this.bad,
    required this.hl,
  });

  static const light = Palette(
    bg: Color(0xFFFAFAF8),
    fg: Color(0xFF1B1B1B),
    muted: Color(0xFF8A8A85),
    line: Color(0xFFE7E6E1),
    card: Color(0xFFFFFFFF),
    good: Color(0xFF2F9E6B),
    bad: Color(0xFFD9534F),
    hl: Color(0xFFFFF4C2),
  );
  static const dark = Palette(
    bg: Color(0xFF141413),
    fg: Color(0xFFECEBE6),
    muted: Color(0xFF8D8C86),
    line: Color(0xFF2B2B29),
    card: Color(0xFF1C1C1B),
    good: Color(0xFF3DB07C),
    bad: Color(0xFFE0605C),
    hl: Color(0xFF4A4220),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: l(bg, other.bg),
      fg: l(fg, other.fg),
      muted: l(muted, other.muted),
      line: l(line, other.line),
      card: l(card, other.card),
      good: l(good, other.good),
      bad: l(bad, other.bad),
      hl: l(hl, other.hl),
    );
  }
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

/// Japanese text style: the `ja` locale makes the engine pick Japanese (not Chinese) glyph forms.
TextStyle jp({double? size, FontWeight? weight, Color? color, double? height}) => TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      locale: const Locale('ja', 'JP'),
      fontFamilyFallback: const ['Noto Sans JP', 'Noto Sans CJK JP', 'Hiragino Sans', 'Yu Gothic', 'Meiryo'],
    );

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.light ? Palette.light : Palette.dark;
  final scheme = ColorScheme.fromSeed(seedColor: p.fg, brightness: b).copyWith(
    primary: p.fg,
    onPrimary: p.bg,
    surface: p.bg,
    onSurface: p.fg,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.card,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.line,
    secondaryContainer: p.line,
    onSecondaryContainer: p.fg,
    outline: p.muted,
    outlineVariant: p.line,
    error: p.bad,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
    dividerColor: p.line,
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.fg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.fg, letterSpacing: -0.3),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.bg,
      indicatorColor: p.line,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: p.bg, indicatorColor: p.line),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: shape, side: BorderSide(color: p.line), foregroundColor: p.fg),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.fg)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.fg)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.fg,
      contentTextStyle: TextStyle(color: p.bg),
      actionTextColor: p.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.muted),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.fg,
      inactiveTrackColor: p.line,
      thumbColor: p.fg,
      overlayColor: p.fg.withValues(alpha: 0.08),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.bg : p.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.fg : p.line),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.fg : Colors.transparent),
      checkColor: WidgetStateProperty.all(p.bg),
      side: BorderSide(color: p.muted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.fg : p.card),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.bg : p.muted),
        side: WidgetStateProperty.all(BorderSide(color: p.line)),
        visualDensity: VisualDensity.compact,
      ),
    ),
  );
}
