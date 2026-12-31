/// The colours of a radar screen: deep pine, with one bright colour for each
/// kind of deadline and coral for what is closest.
library;

import 'package:material_ui/material_ui.dart';

const numerals = 'CalendarNumerals';

/// The same in the light and in the dark.
abstract final class Hues {
  static const ink = Color(0xFF0B2621);
  static const pine = Color(0xFF0C3B33);
  static const coral = Color(0xFFFF6848);
  static const coralInk = Color(0xFF2B0A02);
  static const sun = Color(0xFFFFC043);
  static const mint = Color(0xFFA6E3C7);
  static const night = Color(0xFF04110F);

  /// From the middle of the radar outwards.
  static const rings = [
    Color(0xFF3FA58B),
    Color(0xFF2F907C),
    Color(0xFF1F7264),
    Color(0xFF17594E),
    Color(0xFF114A41),
  ];
}

ThemeData radarTheme(Brightness brightness) {
  final isLight = brightness == Brightness.light;
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1F7264),
    brightness: brightness,
  );
  final scheme = isLight
      ? base.copyWith(
          primary: Hues.pine,
          onPrimary: Colors.white,
          error: const Color(0xFFB4290C),
          onError: Colors.white,
          errorContainer: const Color(0xFFFFD3C8),
          onErrorContainer: Hues.coralInk,
          surface: const Color(0xFFF0F6F2),
          surfaceContainerLowest: Colors.white,
          surfaceContainer: const Color(0xFFE3EEE8),
          surfaceContainerHighest: const Color(0xFFDCE9E2),
          onSurface: Hues.ink,
          onSurfaceVariant: const Color(0xFF4B635C),
          secondaryContainer: const Color(0xFFD5E6DE),
          onSecondaryContainer: Hues.ink,
          outline: const Color(0xFF6E877E),
          outlineVariant: const Color(0xFFC6D6CE),
        )
      : base.copyWith(
          primary: Hues.mint,
          onPrimary: Hues.ink,
          error: const Color(0xFFFF9A83),
          onError: Hues.coralInk,
          errorContainer: const Color(0xFF6A2212),
          onErrorContainer: const Color(0xFFFFDDD4),
          surface: const Color(0xFF081C18),
          surfaceContainerLowest: const Color(0xFF12302A),
          surfaceContainer: const Color(0xFF0E2722),
          surfaceContainerHighest: const Color(0xFF1B3F37),
          onSurface: const Color(0xFFE9F6F0),
          onSurfaceVariant: const Color(0xFFA5C2B8),
          secondaryContainer: const Color(0xFF1E463D),
          onSecondaryContainer: const Color(0xFFE9F6F0),
          outline: const Color(0xFF7F9D92),
          outlineVariant: const Color(0xFF2B5248),
        );
  const comfortable = Size(64, 52);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  final words = ThemeData(brightness: brightness).textTheme;
  TextStyle? title(TextStyle? style, FontWeight weight, double spacing) =>
      style?.copyWith(
        fontWeight: weight,
        letterSpacing: spacing,
        color: scheme.onSurface,
      );
  return ThemeData(
    colorScheme: scheme,
    textTheme: words
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          displaySmall: title(words.displaySmall, FontWeight.w800, -1),
          headlineMedium: title(words.headlineMedium, FontWeight.w800, -0.7),
          headlineSmall: title(words.headlineSmall, FontWeight.w800, -0.5),
          titleLarge: title(words.titleLarge, FontWeight.w700, -0.3),
        ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withAlpha(isLight ? 150 : 180),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: BorderSide(color: scheme.outline, width: 2),
    ),
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: BorderSide.none,
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.primary,
      labelStyle: words.labelLarge!.copyWith(
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurface,
        ),
      ),
      checkmarkColor: scheme.onPrimary,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: isLight ? Hues.pine : const Color(0xFF143D35),
      indicatorColor: Hues.sun,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Hues.ink
              : const Color(0xFFC4E2D8),
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => words.labelMedium!.copyWith(
          fontSize: 13,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFFC4E2D8),
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Hues.sun,
      foregroundColor: Hues.ink,
      elevation: 2,
      shape: shape,
    ),
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 0,
      toolbarHeight: 64,
      titleTextStyle: title(
        words.headlineMedium?.copyWith(fontSize: 27),
        FontWeight.w800,
        -0.7,
      ),
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: comfortable,
        shape: shape,
        textStyle: words.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: comfortable,
        shape: shape,
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        side: BorderSide.none,
        textStyle: words.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: shape,
        textStyle: words.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 48),
        selectedBackgroundColor: scheme.primary,
        selectedForegroundColor: scheme.onPrimary,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
