/// The colours of a tear-off daily calendar: green print on white paper, red
/// for the days that matter now.
library;

import 'package:material_ui/material_ui.dart';

const numerals = 'CalendarNumerals';

ThemeData radarTheme(Brightness brightness) {
  final isLight = brightness == Brightness.light;
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF17693B),
    brightness: brightness,
  );
  final scheme = isLight
      ? base.copyWith(
          primary: const Color(0xFF17693B),
          onPrimary: Colors.white,
          error: const Color(0xFFB3201E),
          onError: Colors.white,
          surface: const Color(0xFFEFF4F0),
          surfaceContainerLowest: Colors.white,
          surfaceContainer: const Color(0xFFE6EDE8),
          onSurface: const Color(0xFF17211B),
          onSurfaceVariant: const Color(0xFF4A574F),
          secondaryContainer: const Color(0xFFDDEFE2),
          onSecondaryContainer: const Color(0xFF123822),
          outlineVariant: const Color(0xFFCBD5CE),
        )
      : base.copyWith(
          primary: const Color(0xFF8AD6A6),
          onPrimary: const Color(0xFF00391B),
          error: const Color(0xFFFFB4AB),
          onError: const Color(0xFF690005),
          surface: const Color(0xFF0F1411),
          surfaceContainerLowest: const Color(0xFF1A211C),
          surfaceContainer: const Color(0xFF161C18),
          onSurface: const Color(0xFFE2E8E3),
          onSurfaceVariant: const Color(0xFFB4C0B8),
          secondaryContainer: const Color(0xFF213A2B),
          onSecondaryContainer: const Color(0xFFD3EBDB),
          outlineVariant: const Color(0xFF3B4740),
        );
  const comfortable = Size(64, 48);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    colorScheme: scheme,
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withAlpha(isLight ? 150 : 180),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: BorderSide(color: scheme.outline, width: 2),
    ),
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.secondaryContainer,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
    ),
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: comfortable, shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: comfortable, shape: shape),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: comfortable, shape: shape),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
