import 'package:flutter/material.dart';

import '../../domain/entities/appearance_theme.dart';
import 'app_palette.dart';

export 'app_palette.dart';

abstract final class AppColors {
  static const connected = Color(0xFF245C43);
  static const connectedSurface = Color(0xFFEAF1E7);
  static const connectedDark = Color(0xFFB1E1B9);
  static const warning = Color(0xFF85541C);
  static const warningSurface = Color(0xFFFFF0D7);
  static const warningDark = Color(0xFFFFDFAD);
  static const warningDarkSurface = Color(0xFF392D1D);
  static const danger = Color(0xFFA73D32);
}

final _themes = <(AppearanceTheme, bool), ThemeData>{};

ThemeData presenterTheme({
  required AppearanceTheme appearance,
  required bool dark,
}) {
  final theme = appTheme(appearance: appearance, dark: dark);
  return dark
      ? theme.copyWith(
          extensions: [AppPalette.forTheme(appearance).forDarkPanel()],
        )
      : theme;
}

ThemeData appTheme({
  bool dark = false,
  AppearanceTheme appearance = AppearanceTheme.standard,
}) => _themes.putIfAbsent((
  appearance,
  dark,
), () => _buildTheme(appearance, dark));

ThemeData _buildTheme(AppearanceTheme appearance, bool dark) {
  final palette = AppPalette.forTheme(appearance);
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.action,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: dark ? palette.accent : palette.action,
    onPrimary: dark ? palette.dark : Colors.white,
    primaryContainer: dark ? palette.darkSurface : palette.selection,
    onPrimaryContainer: dark ? palette.accent : palette.ink,
    surface: dark ? palette.dark : Colors.white,
    onSurface: dark ? Colors.white : palette.ink,
    onSurfaceVariant: dark ? palette.darkText : palette.muted,
    error: dark ? const Color(0xFFFFB4A9) : AppColors.danger,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Inter',
    extensions: [palette],
  );
  final focusBorder = BorderSide(color: scheme.primary, width: 2);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? palette.dark : palette.canvas,
    textTheme: base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
    dividerColor: dark ? palette.darkBorder : palette.border,
    cardTheme: CardThemeData(
      color: dark ? palette.darkSurface : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? palette.darkBorder : palette.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? palette.darkSurface : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: dark ? BorderSide(color: palette.darkBorder) : BorderSide.none,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: scheme.onPrimary, width: 2)
                  : null,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: scheme.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? focusBorder
                  : BorderSide(color: dark ? palette.darkText : palette.border),
            ),
          ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style:
          IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: scheme.onSurface,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.focused) ? focusBorder : null,
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.focused) ? focusBorder : null,
            ),
          ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 500),
    ),
  );
}
