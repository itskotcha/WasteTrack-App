import 'package:flutter/material.dart';

import 'app_colors.dart';

/// ตัวอักษร IBM Plex Sans Thai ตามสไตล์ข้อความใน Figma (line height 1.4)
class AppText {
  static const family = 'IBMPlexSansThai';

  static const title = TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.4);
  static const headline = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4);
  static const body = TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.4);
  static const bodyStrong = TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.4);
  static const label = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.4);
  static const caption = TextStyle(fontSize: 12, fontWeight: FontWeight.w400, height: 1.4);
  static const buttonLarge = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.4);
}

class AppTheme {
  static ThemeData dark = _build(Brightness.dark, AppColors.dark);
  static ThemeData light = _build(Brightness.light, AppColors.light);

  static ThemeData _build(Brightness brightness, AppColors c) {
    final scheme = ColorScheme.fromSeed(
      seedColor: c.accentPrimary,
      brightness: brightness,
    ).copyWith(
      primary: c.accentPrimary,
      onPrimary: c.textOnAccent,
      surface: c.bgSurface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      outline: c.borderDefault,
      error: c.statusFailed,
    );

    TextStyle t(TextStyle s, Color color) => s.copyWith(color: color);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppText.family,
      scaffoldBackgroundColor: c.bgCanvas,
      canvasColor: c.bgCanvas,
      dividerColor: c.borderDefault,
      extensions: [c],
      textTheme: TextTheme(
        titleLarge: t(AppText.title, c.textPrimary),
        titleMedium: t(AppText.headline, c.textPrimary),
        bodyLarge: t(AppText.body, c.textPrimary),
        bodyMedium: t(AppText.body, c.textPrimary),
        labelLarge: t(AppText.label, c.textPrimary),
        bodySmall: t(AppText.caption, c.textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.bgSurface,
        modalBackgroundColor: c.bgSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      splashFactory: InkRipple.splashFactory,
    );
  }
}
