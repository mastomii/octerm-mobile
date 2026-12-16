import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

/// The desktop app's palette (`theme.rs`): dark navy with a mint accent.
class Pal {
  final Color window, content, elevated, control, hover, active, border, borderHi, text, dim, faint, accent, accentSoft, onAccent, selection, green, amber, red, blue;
  const Pal({
    required this.window,
    required this.content,
    required this.elevated,
    required this.control,
    required this.hover,
    required this.active,
    required this.border,
    required this.borderHi,
    required this.text,
    required this.dim,
    required this.faint,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.selection,
    required this.green,
    required this.amber,
    required this.red,
    required this.blue,
  });

  static const dark = Pal(
    window: Color(0xFF080B0F),
    content: Color(0xFF0D1117),
    elevated: Color(0xFF131920),
    control: Color(0xFF111720),
    hover: Color(0xFF19212B),
    active: Color(0xFF212A36),
    border: Color(0xFF1D242E),
    borderHi: Color(0xFF2B3441),
    text: Color(0xFFE6EDF3),
    dim: Color(0xFF9AA6B4),
    faint: Color(0xFF5E6A79),
    accent: Color(0xFF3DDC97),
    accentSoft: Color(0xFF0F2A20),
    onAccent: Color(0xFF05140D),
    selection: Color(0xFF163A2B),
    green: Color(0xFF3FB950),
    amber: Color(0xFFD9A23C),
    red: Color(0xFFF06A6A),
    blue: Color(0xFF58A6FF),
  );

  static const light = Pal(
    window: Color(0xFFECEEE9),
    content: Color(0xFFF6F7F4),
    elevated: Color(0xFFFFFFFF),
    control: Color(0xFFFFFFFF),
    hover: Color(0xFFE8EAE4),
    active: Color(0xFFDFE2DA),
    border: Color(0xFFDFE2DB),
    borderHi: Color(0xFFCDD1C8),
    text: Color(0xFF14171C),
    dim: Color(0xFF555B66),
    faint: Color(0xFF8A909A),
    accent: Color(0xFF0F8A5F),
    accentSoft: Color(0xFFDDF1E7),
    onAccent: Color(0xFFFFFFFF),
    selection: Color(0xFFC9EAD9),
    green: Color(0xFF1A7F37),
    amber: Color(0xFF9A6700),
    red: Color(0xFFC9302C),
    blue: Color(0xFF1F6FD1),
  );

  static Pal of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// A stable colour for a tag, like the desktop's tag dots.
  Color tagColor(String tag) {
    final hues = [accent, blue, green, amber, const Color(0xFFC98BF0), const Color(0xFF4FC1D9), red];
    var h = 0;
    for (final c in tag.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return hues[h % hues.length];
  }
}

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Pal.dark : Pal.light;
  final scheme = ColorScheme(
    brightness: b,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.blue,
    onSecondary: p.onAccent,
    secondaryContainer: p.accentSoft,
    onSecondaryContainer: p.text,
    error: p.red,
    onError: Colors.white,
    surface: p.content,
    onSurface: p.text,
    surfaceContainerLowest: p.window,
    surfaceContainerLow: p.control,
    surfaceContainer: p.elevated,
    surfaceContainerHigh: p.hover,
    surfaceContainerHighest: p.active,
    onSurfaceVariant: p.dim,
    outline: p.borderHi,
    outlineVariant: p.border,
  );
  const body = 'Inter';
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: body, brightness: b);
  return base.copyWith(
    scaffoldBackgroundColor: p.content,
    // Pages slide in from the side and fade, like Android 14's own screens.
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: p.content),
    }),
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text).copyWith(
          headlineSmall: base.textTheme.headlineSmall?.copyWith(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, color: p.text, letterSpacing: -0.3),
          titleLarge: base.textTheme.titleLarge?.copyWith(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, color: p.text),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.content,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, fontSize: 22, color: p.text, letterSpacing: -0.3),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.window,
      indicatorColor: p.accentSoft,
      surfaceTintColor: Colors.transparent,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? p.text : p.dim,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? p.accent : p.dim)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.control,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: TextStyle(color: p.faint),
      labelStyle: TextStyle(color: p.dim),
      floatingLabelStyle: TextStyle(color: p.accent),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.accent, width: 1.4)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: p.borderHi),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.accent)),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: p.dim, textColor: p.text),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.elevated, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: p.borderHi),
    dialogTheme: DialogThemeData(backgroundColor: p.elevated, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: p.active, contentTextStyle: TextStyle(color: p.text, fontFamily: body)),
    chipTheme: ChipThemeData(backgroundColor: p.control, side: BorderSide(color: p.border), labelStyle: TextStyle(fontFamily: 'Inter', color: p.text, fontSize: 13), selectedColor: p.accentSoft),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.dim),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.control),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.borderHi),
    ),
    tabBarTheme: TabBarThemeData(labelColor: p.text, unselectedLabelColor: p.dim, indicatorColor: p.accent, dividerColor: p.border),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
    popupMenuTheme: PopupMenuThemeData(color: p.elevated, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.border))),
  );
}

// --- terminal colour schemes (`scheme.rs`) --------------------------------------------------

class TermScheme {
  final String name;
  final List<int> ansi;
  final int bg, fg, cursor, selection;
  const TermScheme(this.name, this.ansi, this.bg, this.fg, this.cursor, this.selection);

  TerminalTheme get theme {
    Color c(int v) => Color(0xFF000000 | v);
    return TerminalTheme(
      cursor: c(cursor),
      selection: c(selection).withValues(alpha: 0.75),
      foreground: c(fg),
      background: c(bg),
      black: c(ansi[0]),
      red: c(ansi[1]),
      green: c(ansi[2]),
      yellow: c(ansi[3]),
      blue: c(ansi[4]),
      magenta: c(ansi[5]),
      cyan: c(ansi[6]),
      white: c(ansi[7]),
      brightBlack: c(ansi[8]),
      brightRed: c(ansi[9]),
      brightGreen: c(ansi[10]),
      brightYellow: c(ansi[11]),
      brightBlue: c(ansi[12]),
      brightMagenta: c(ansi[13]),
      brightCyan: c(ansi[14]),
      brightWhite: c(ansi[15]),
      searchHitBackground: const Color(0xFFFFDF5D),
      searchHitBackgroundCurrent: const Color(0xFFFF9632),
      searchHitForeground: const Color(0xFF000000),
    );
  }
}

const octermNight = TermScheme('Octerm Night', [
  0x1C232D, 0xF06A6A, 0x3DDC97, 0xE5B85C, 0x5DA9F6, 0xC28CF0, 0x4FCBD9, 0xC9D1DB, //
  0x4E5968, 0xFF8C8C, 0x6CF0B4, 0xF6CF7C, 0x86C1FF, 0xD8AEFF, 0x7FE0EA, 0xF4F7FA,
], 0x0D1117, 0xD7DEE7, 0x3DDC97, 0x1F4A39);

const octermDay = TermScheme('Octerm Day', [
  0x14171C, 0xC9302C, 0x0F8A5F, 0x9A6700, 0x1F6FD1, 0x8250DF, 0x1B7C83, 0x6B717B, //
  0x555B66, 0xA40E26, 0x1A7F37, 0x7D4E00, 0x218BFF, 0xA475F9, 0x3192AA, 0x8A909A,
], 0xF6F7F4, 0x14171C, 0x0F8A5F, 0xC9EAD9);

const termSchemes = <TermScheme>[
  TermScheme('Dracula', [
    0x21222C, 0xFF5555, 0x50FA7B, 0xF1FA8C, 0xBD93F9, 0xFF79C6, 0x8BE9FD, 0xF8F8F2, //
    0x6272A4, 0xFF6E6E, 0x69FF94, 0xFFFFA5, 0xD6ACFF, 0xFF92DF, 0xA4FFFF, 0xFFFFFF,
  ], 0x282A36, 0xF8F8F2, 0xF8F8F2, 0x44475A),
  TermScheme('Nord', [
    0x3B4252, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x88C0D0, 0xE5E9F0, //
    0x4C566A, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x8FBCBB, 0xECEFF4,
  ], 0x2E3440, 0xD8DEE9, 0xD8DEE9, 0x434C5E),
  TermScheme('Solarized Dark', [
    0x073642, 0xDC322F, 0x859900, 0xB58900, 0x268BD2, 0xD33682, 0x2AA198, 0xEEE8D5, //
    0x586E75, 0xCB4B16, 0x93A1A1, 0x839496, 0x657B83, 0x6C71C4, 0x93A1A1, 0xFDF6E3,
  ], 0x002B36, 0x839496, 0x93A1A1, 0x073642),
  TermScheme('Gruvbox Dark', [
    0x282828, 0xCC241D, 0x98971A, 0xD79921, 0x458588, 0xB16286, 0x689D6A, 0xA89984, //
    0x928374, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0xEBDBB2,
  ], 0x282828, 0xEBDBB2, 0xEBDBB2, 0x504945),
  TermScheme('One Dark', [
    0x282C34, 0xE06C75, 0x98C379, 0xE5C07B, 0x61AFEF, 0xC678DD, 0x56B6C2, 0xABB2BF, //
    0x5C6370, 0xE06C75, 0x98C379, 0xE5C07B, 0x61AFEF, 0xC678DD, 0x56B6C2, 0xFFFFFF,
  ], 0x282C34, 0xABB2BF, 0x528BFF, 0x3E4451),
  TermScheme('Tokyo Night', [
    0x15161E, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6, //
    0x414868, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xC0CAF5,
  ], 0x1A1B26, 0xC0CAF5, 0xC0CAF5, 0x33467C),
];

const schemeNames = ['Octerm', 'Dracula', 'Nord', 'Solarized Dark', 'Gruvbox Dark', 'One Dark', 'Tokyo Night'];

/// "Octerm" follows the app theme (Night on dark, Day on light), like the desktop.
TermScheme schemeFor(String name, Brightness b) {
  if (name.isEmpty || name == 'Octerm' || name.startsWith('Octerm')) {
    if (name == 'Octerm Night') return octermNight;
    if (name == 'Octerm Day') return octermDay;
    return b == Brightness.dark ? octermNight : octermDay;
  }
  return termSchemes.where((s) => s.name == name).firstOrNull ?? (b == Brightness.dark ? octermNight : octermDay);
}
