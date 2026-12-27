import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';

/// The height of a row of a popup menu.
const menuItemHeight = 40.0;

final _boxShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));

/// The neutral colors of a theme, which the accent never tints.
typedef _Neutrals = ({
  Color background,
  Color card,
  Color container,
  Color raised,
  Color highest,
  Color bright,
  Color sheet,
  Color menu,
  Color handle,
  Color outline,
  Color muted,
  Color text,
  Color error,
});

const _Neutrals _dark = (
  background: Color(0xFF1C1C1C),
  card: Color(0xFF262626),
  container: Color(0xFF2E2E2E),
  raised: Color(0xFF343434),
  highest: Color(0xFF3D3D3D),
  bright: Color(0xFF444444),
  sheet: Color(0xFF262626),
  menu: Color(0xFF343434),
  handle: Color(0xFF5A5A5A),
  outline: Color(0xFF7A7A7A),
  muted: Color(0xFFA7A7A7),
  text: Colors.white,
  error: Color(0xFFFF5C6C),
);

const _Neutrals _light = (
  background: Colors.white,
  card: Color(0xFFF3F3F3),
  container: Color(0xFFEEEEEE),
  raised: Color(0xFFE8E8E8),
  highest: Color(0xFFDEDEDE),
  bright: Colors.white,
  sheet: Colors.white,
  menu: Colors.white,
  handle: Color(0xFFC4C4C4),
  outline: Color(0xFF8A8A8A),
  muted: Color(0xFF636363),
  text: Color(0xFF121212),
  error: Color(0xFFC62839),
);

/// What covers the page behind a dialog or a sheet, dark enough for the gray buttons there not to blend with them.
const _barrier = Colors.black54;

/// The title of a dialog, a sheet or a part of a page.
const titleStyle = TextStyle(fontSize: 19, fontWeight: FontWeight.w700);

/// The theme of the app: neutral grays, with [accent] on what is selected or to press.
ThemeData appThemeOf({
  required Brightness brightness,
  required Color accent,
  bool trueBlack = false,
  PageTransitionsTheme? pageTransitions,
  List<String>? fontFallback,
}) {
  final dark = brightness == Brightness.dark;
  final black = trueBlack && dark;
  final neutrals = dark ? _dark : _light;
  final colors = _colors(brightness, accent, neutrals, black ? Colors.black : neutrals.background);
  Color navigationColor(Set<WidgetState> states) =>
      states.contains(WidgetState.selected) ? neutrals.text : neutrals.muted;
  return ThemeData(
    brightness: brightness,
    colorScheme: colors,
    typography: Typography.material2021(
      platform: defaultTargetPlatform,
      colorScheme: colors,
      englishLike: Typography.englishLike2021.apply(letterSpacingFactor: 0),
    ),
    scaffoldBackgroundColor: colors.surface,
    cardTheme: CardThemeData(
      color: black ? const Color(0xFF1A1A1A) : neutrals.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: _boxShape,
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: neutrals.text),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(neutrals.card),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      constraints: const BoxConstraints.tightFor(height: 44),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
      textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 15, color: neutrals.text)),
      hintStyle: WidgetStatePropertyAll(TextStyle(fontSize: 15, color: neutrals.muted)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: neutrals.raised,
      floatingLabelStyle: TextStyle(color: neutrals.muted),
      border: const UnderlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: neutrals.raised,
      selectedColor: neutrals.text,
      showCheckmark: false,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.surface : neutrals.text,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(color: navigationColor(states))),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: navigationColor(states),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: neutrals.text)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: neutrals.raised,
        foregroundColor: neutrals.text,
        selectedBackgroundColor: neutrals.text,
        selectedForegroundColor: colors.surface,
        side: BorderSide(color: neutrals.card),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: colors.onPrimary,
    ),
    dividerTheme: DividerThemeData(color: neutrals.raised),
    canvasColor: neutrals.menu,
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: neutrals.sheet,
      modalBarrierColor: _barrier,
      dragHandleColor: neutrals.handle,
      dragHandleSize: const Size(36, 4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: neutrals.menu,
      elevation: 8,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      shape: _boxShape,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 15, color: neutrals.text)),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(neutrals.menu),
        shape: WidgetStatePropertyAll(_boxShape),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: neutrals.sheet,
      barrierColor: _barrier,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: titleStyle.copyWith(color: neutrals.text),
      contentTextStyle: TextStyle(fontSize: 15, height: 1.4, color: neutrals.muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: neutrals.text,
      contentTextStyle: TextStyle(fontSize: 14, color: neutrals.background),
      actionTextColor: neutrals.background,
      shape: _boxShape,
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? colors.onPrimary : neutrals.muted,
      ),
    ),
    pageTransitionsTheme: pageTransitions,
    fontFamilyFallback: fontFallback,
  );
}

/// The color of the text on [accent].
Color onAccent(Color accent) => accent == Colors.white ? Colors.black : Colors.white;

/// The color [accent] shows as. White would not show on the light theme: it is black there.
Color shownAccent(AccentColor accent, Brightness brightness) =>
    accent == AccentColor.white && brightness == Brightness.light ? Colors.black : accent.color;

/// The colors that Material has no name for.
extension AppColors on ColorScheme {
  Color get warning => brightness == Brightness.dark ? Colors.amber : const Color(0xFF8A5A00);

  /// The heart of a liked post.
  Color get liked => const Color(0xFFFF4D67);

  /// The background of a page made of cards. White cards need it gray in the light theme.
  Color get cardsPage => brightness == Brightness.dark ? surface : surfaceContainer;

  Color get skeletonLight => onSurface.withValues(alpha: brightness == Brightness.dark ? 0.26 : 0.03);

  /// The accent, or blue when the accent would look like the text around the link.
  Color get link => HSLColor.fromColor(primary).saturation == 0 ? twitterBlue : primary;
}

ColorScheme _colors(Brightness brightness, Color accent, _Neutrals neutrals, Color background) {
  return ThemeData(brightness: brightness).colorScheme.copyWith(
    primary: accent,
    onPrimary: onAccent(accent),
    primaryContainer: neutrals.raised,
    onPrimaryContainer: neutrals.text,
    secondary: neutrals.text,
    onSecondary: background,
    secondaryContainer: neutrals.highest,
    onSecondaryContainer: neutrals.text,
    tertiaryContainer: neutrals.raised,
    onTertiaryContainer: neutrals.text,
    error: neutrals.error,
    onError: neutrals.background,
    surface: background,
    surfaceDim: background,
    surfaceBright: neutrals.bright,
    surfaceContainerLowest: background,
    surfaceContainerLow: neutrals.card,
    surfaceContainer: neutrals.container,
    surfaceContainerHigh: neutrals.raised,
    surfaceContainerHighest: neutrals.highest,
    surfaceTint: Colors.transparent,
    onSurface: neutrals.text,
    onSurfaceVariant: neutrals.muted,
    outline: neutrals.outline,
    outlineVariant: neutrals.highest,
  );
}
