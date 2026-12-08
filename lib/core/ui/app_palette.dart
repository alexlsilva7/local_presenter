import 'package:flutter/material.dart';

import '../../domain/entities/appearance_theme.dart';

class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette._({
    required this.appearance,
    required this.action,
    required this.accent,
    required this.dark,
    required this.canvas,
    required this.ink,
    required this.muted,
    required this.darkText,
    required this.border,
    required this.selection,
  });

  final AppearanceTheme appearance;
  final Color action;
  final Color accent;
  final Color dark;
  final Color canvas;
  final Color ink;
  final Color muted;
  final Color darkText;
  final Color border;
  final Color selection;

  Color get darkSurface => Color.lerp(dark, darkText, .09)!;
  Color get darkBorder => Color.lerp(dark, darkText, .28)!;

  AppPalette forDarkPanel() => AppPalette._(
    appearance: appearance,
    action: accent,
    accent: accent,
    dark: dark,
    canvas: darkSurface,
    ink: Colors.white,
    muted: darkText,
    darkText: darkText,
    border: darkBorder,
    selection: Color.alphaBlend(accent.withValues(alpha: .18), dark),
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ??
      forTheme(AppearanceTheme.standard);

  static AppPalette forTheme(AppearanceTheme theme) => switch (theme) {
    AppearanceTheme.indigoCyan => const AppPalette._(
      appearance: AppearanceTheme.indigoCyan,
      action: Color(0xFF4438CF),
      accent: Color(0xFF57F1F4),
      dark: Color(0xFF0D1229),
      canvas: Color(0xFFF4F5FF),
      ink: Color(0xFF1B203B),
      muted: Color(0xFF525B7B),
      darkText: Color(0xFFAEBADD),
      border: Color(0xFFDADDF0),
      selection: Color(0xFFE8E7FF),
    ),
    AppearanceTheme.graphiteLime => const AppPalette._(
      appearance: AppearanceTheme.graphiteLime,
      action: Color(0xFF353939),
      accent: Color(0xFFD2FF4B),
      dark: Color(0xFF151819),
      canvas: Color(0xFFF4F6F4),
      ink: Color(0xFF212725),
      muted: Color(0xFF53605B),
      darkText: Color(0xFFB5C1B9),
      border: Color(0xFFD9DFDC),
      selection: Color(0xFFE6EBE7),
    ),
    AppearanceTheme.violetPink => const AppPalette._(
      appearance: AppearanceTheme.violetPink,
      action: Color(0xFF6A29CA),
      accent: Color(0xFFFF8FDD),
      dark: Color(0xFF181126),
      canvas: Color(0xFFFAF5FF),
      ink: Color(0xFF2C1B3C),
      muted: Color(0xFF63536E),
      darkText: Color(0xFFCCB9DF),
      border: Color(0xFFE5D9F0),
      selection: Color(0xFFF0E2FF),
    ),
    AppearanceTheme.steelOrange => const AppPalette._(
      appearance: AppearanceTheme.steelOrange,
      action: Color(0xFF234A6B),
      accent: Color(0xFFFF8A52),
      dark: Color(0xFF10191F),
      canvas: Color(0xFFF3F6F8),
      ink: Color(0xFF172833),
      muted: Color(0xFF4A606E),
      darkText: Color(0xFFB2C4CF),
      border: Color(0xFFD7E0E6),
      selection: Color(0xFFE4EDF4),
    ),
    AppearanceTheme.cobaltApricot => const AppPalette._(
      appearance: AppearanceTheme.cobaltApricot,
      action: Color(0xFF254BCC),
      accent: Color(0xFFFFD3A1),
      dark: Color(0xFF141B35),
      canvas: Color(0xFFF4F6FC),
      ink: Color(0xFF1B2137),
      muted: Color(0xFF525E78),
      darkText: Color(0xFFB9C4DC),
      border: Color(0xFFD9DFEE),
      selection: Color(0xFFE5ECFF),
    ),
    AppearanceTheme.plumLavender => const AppPalette._(
      appearance: AppearanceTheme.plumLavender,
      action: Color(0xFF653B85),
      accent: Color(0xFFEDC8FF),
      dark: Color(0xFF261A32),
      canvas: Color(0xFFFAF6FC),
      ink: Color(0xFF2C2035),
      muted: Color(0xFF665875),
      darkText: Color(0xFFCFC0DA),
      border: Color(0xFFE5DCEB),
      selection: Color(0xFFF0E4F7),
    ),
    AppearanceTheme.terracottaHoney => const AppPalette._(
      appearance: AppearanceTheme.terracottaHoney,
      action: Color(0xFF9C422F),
      accent: Color(0xFFFFDF9C),
      dark: Color(0xFF2D1D17),
      canvas: Color(0xFFFCF6F0),
      ink: Color(0xFF30211E),
      muted: Color(0xFF72574F),
      darkText: Color(0xFFD6C2B8),
      border: Color(0xFFEADDD3),
      selection: Color(0xFFF7E6DF),
    ),
    AppearanceTheme.greenLime => const AppPalette._(
      appearance: AppearanceTheme.greenLime,
      action: Color(0xFF245C43),
      accent: Color(0xFFD9EDAB),
      dark: Color(0xFF111D18),
      canvas: Color(0xFFF6F7F3),
      ink: Color(0xFF1E3029),
      muted: Color(0xFF5F7068),
      darkText: Color(0xFFB4C4BA),
      border: Color(0xFFDDE4DE),
      selection: Color(0xFFEAF1E7),
    ),
  };

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) => t < .5 ? this : other ?? this;
}
