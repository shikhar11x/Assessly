import 'package:flutter/material.dart';
import '../brand.dart';

/// Design-system colours that are not part of Material's ColorScheme.
/// Read with: `context.colors` (see app_theme.dart).
class AppColors extends ThemeExtension<AppColors> {
  final Color canvas;
  final Color surface;
  final Color sidebar;
  final Color secondarySurface;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primarySoft;
  final Color navy;
  final Color success;
  final Color warning;
  final Color danger;

  const AppColors({
    required this.canvas,
    required this.surface,
    required this.sidebar,
    required this.secondarySurface,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.primarySoft,
    required this.navy,
    required this.success,
    required this.warning,
    required this.danger,
  });

  static const light = AppColors(
    canvas: Color(0xFFF5F6FB),
    surface: Color(0xFFFFFFFF),
    sidebar: Color(0xFFFFFFFF),
    secondarySurface: Color(0xFFF1F2F9),
    border: Color(0xFFE6E8F0),
    text: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    textMuted: Color(0xFF94A3B8),
    primary: Brand.accent,
    primarySoft: Color(0xFFEEF0FF),
    navy: Color(0xFF0F172A),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static const dark = AppColors(
    canvas: Color(0xFF0D1117),
    surface: Color(0xFF161B22),
    sidebar: Color(0xFF010409),
    secondarySurface: Color(0xFF21262D),
    border: Color(0xFF30363D),
    text: Color(0xFFE6EDF3),
    textSecondary: Color(0xFF8B949E),
    textMuted: Color(0xFF6E7681),
    primary: Brand.accentDark,
    primarySoft: Color(0xFF1E2140),
    navy: Color(0xFF21262D),
    success: Color(0xFF3FB950),
    warning: Color(0xFFD29922),
    danger: Color(0xFFF85149),
  );

  @override
  AppColors copyWith({
    Color? canvas, Color? surface, Color? sidebar, Color? secondarySurface, Color? border,
    Color? text, Color? textSecondary, Color? textMuted, Color? primary, Color? primarySoft,
    Color? navy, Color? success, Color? warning, Color? danger,
  }) =>
      AppColors(
        canvas: canvas ?? this.canvas,
        surface: surface ?? this.surface,
        sidebar: sidebar ?? this.sidebar,
        secondarySurface: secondarySurface ?? this.secondarySurface,
        border: border ?? this.border,
        text: text ?? this.text,
        textSecondary: textSecondary ?? this.textSecondary,
        textMuted: textMuted ?? this.textMuted,
        primary: primary ?? this.primary,
        primarySoft: primarySoft ?? this.primarySoft,
        navy: navy ?? this.navy,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) => t < 0.5 || other is! AppColors ? this : other;
}
