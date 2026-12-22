import 'package:flutter/material.dart';

/// สีของแอป ตรงกับตัวแปรใน Figma (คอลเลกชัน "App (Dark)" และ "App (Light)")
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSurfaceRaised,
    required this.bgSubtle,
    required this.borderDefault,
    required this.textPrimary,
    required this.textSecondary,
    required this.textOnAccent,
    required this.accentPrimary,
    required this.statusPending,
    required this.statusCollected,
    required this.statusSkipped,
    required this.statusFailed,
    required this.statusAlert,
    required this.statusTruck,
    required this.statusRequest,
    required this.tintAccent,
    required this.tintCollected,
    required this.tintFailed,
    required this.tintAlert,
    required this.tintTruck,
    required this.tintSkipped,
    required this.overlaySurface,
  });

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSurfaceRaised;
  final Color bgSubtle;
  final Color borderDefault;
  final Color textPrimary;
  final Color textSecondary;
  final Color textOnAccent;
  final Color accentPrimary;
  final Color statusPending;
  final Color statusCollected;
  final Color statusSkipped;
  final Color statusFailed;
  final Color statusAlert;
  final Color statusTruck;
  final Color statusRequest;
  final Color tintAccent;
  final Color tintCollected;
  final Color tintFailed;
  final Color tintAlert;
  final Color tintTruck;
  final Color tintSkipped;
  final Color overlaySurface;

  static const dark = AppColors(
    bgCanvas: Color(0xFF0F120F),
    bgSurface: Color(0xFF171B17),
    bgSurfaceRaised: Color(0xFF242A24),
    bgSubtle: Color(0xFF242A24),
    borderDefault: Color(0xFF3A4139),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFB4BBB1),
    textOnAccent: Color(0xFFFFFFFF),
    accentPrimary: Color(0xFF22A55A),
    statusPending: Color(0xFF64748B),
    statusCollected: Color(0xFF22A55A),
    statusSkipped: Color(0xFFF59E0B),
    statusFailed: Color(0xFFEF4444),
    statusAlert: Color(0xFFFACC15),
    statusTruck: Color(0xFF3B82F6),
    statusRequest: Color(0xFF8B5CF6),
    tintAccent: Color(0x2E22A55A),
    tintCollected: Color(0x3322A55A),
    tintFailed: Color(0x33EF4444),
    tintAlert: Color(0x29FACC15),
    tintTruck: Color(0x333B82F6),
    tintSkipped: Color(0x29F59E0B),
    overlaySurface: Color(0xF0171B17),
  );

  static const light = AppColors(
    bgCanvas: Color(0xFFF4F6F3),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceRaised: Color(0xFFE6E9E4),
    bgSubtle: Color(0xFFE6E9E4),
    borderDefault: Color(0xFFD2D7CF),
    textPrimary: Color(0xFF0F120F),
    textSecondary: Color(0xFF586157),
    textOnAccent: Color(0xFFFFFFFF),
    accentPrimary: Color(0xFF1B7F45),
    statusPending: Color(0xFF64748B),
    statusCollected: Color(0xFF1B7F45),
    statusSkipped: Color(0xFFB45309),
    statusFailed: Color(0xFFDC2626),
    statusAlert: Color(0xFFCA8A04),
    statusTruck: Color(0xFF2563EB),
    statusRequest: Color(0xFF7C3AED),
    tintAccent: Color(0x1F1B7F45),
    tintCollected: Color(0x1F1B7F45),
    tintFailed: Color(0x1FDC2626),
    tintAlert: Color(0x24CA8A04),
    tintTruck: Color(0x1F2563EB),
    tintSkipped: Color(0x1FB45309),
    overlaySurface: Color(0xF0FFFFFF),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bgCanvas: l(bgCanvas, other.bgCanvas),
      bgSurface: l(bgSurface, other.bgSurface),
      bgSurfaceRaised: l(bgSurfaceRaised, other.bgSurfaceRaised),
      bgSubtle: l(bgSubtle, other.bgSubtle),
      borderDefault: l(borderDefault, other.borderDefault),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textOnAccent: l(textOnAccent, other.textOnAccent),
      accentPrimary: l(accentPrimary, other.accentPrimary),
      statusPending: l(statusPending, other.statusPending),
      statusCollected: l(statusCollected, other.statusCollected),
      statusSkipped: l(statusSkipped, other.statusSkipped),
      statusFailed: l(statusFailed, other.statusFailed),
      statusAlert: l(statusAlert, other.statusAlert),
      statusTruck: l(statusTruck, other.statusTruck),
      statusRequest: l(statusRequest, other.statusRequest),
      tintAccent: l(tintAccent, other.tintAccent),
      tintCollected: l(tintCollected, other.tintCollected),
      tintFailed: l(tintFailed, other.tintFailed),
      tintAlert: l(tintAlert, other.tintAlert),
      tintTruck: l(tintTruck, other.tintTruck),
      tintSkipped: l(tintSkipped, other.tintSkipped),
      overlaySurface: l(overlaySurface, other.overlaySurface),
    );
  }
}

extension AppColorsX on BuildContext {
  /// ใช้ `context.colors.textPrimary` แทนการเขียนสีตายตัว
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
