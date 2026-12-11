import 'package:flutter/material.dart';

/// Semantic color tokens supporting both Light and Dark themes on a single
/// cool-graphite neutral family and one locked emerald accent.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color diffRemovedBg;
  final Color diffRemovedText;
  final Color diffAddedBg;
  final Color diffAddedText;

  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.diffRemovedBg,
    required this.diffRemovedText,
    required this.diffAddedBg,
    required this.diffAddedText,
  });

  static const light = AppColors(
    background: Color(0xFFF3F5F8),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEAECEF),
    border: Color(0xFFD8DEE6),
    accent: Color(0xFF059669),
    accentSoft: Color(0x18059669),
    onAccent: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF0F1419),
    textSecondary: Color(0xFF4B5563),
    textMuted: Color(0xFF8892A0),
    diffRemovedBg: Color(0x1FEF4444),
    diffRemovedText: Color(0xFFB91C1C),
    diffAddedBg: Color(0x1F059669),
    diffAddedText: Color(0xFF047857),
  );

  static const dark = AppColors(
    background: Color(0xFF0A0C10),
    surface: Color(0xFF13161C),
    surfaceElevated: Color(0xFF1B2029),
    border: Color(0xFF262C38),
    accent: Color(0xFF10B981),
    accentSoft: Color(0x1A10B981),
    onAccent: Color(0xFF06281B),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFF9CA3AF),
    textMuted: Color(0xFF6B7280),
    diffRemovedBg: Color(0x2EEF4444),
    diffRemovedText: Color(0xFFFCA5A5),
    diffAddedBg: Color(0x2610B981),
    diffAddedText: Color(0xFF6EE7B7),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? diffRemovedBg,
    Color? diffRemovedText,
    Color? diffAddedBg,
    Color? diffAddedText,
  }) {
    return AppColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      diffRemovedBg: diffRemovedBg ?? this.diffRemovedBg,
      diffRemovedText: diffRemovedText ?? this.diffRemovedText,
      diffAddedBg: diffAddedBg ?? this.diffAddedBg,
      diffAddedText: diffAddedText ?? this.diffAddedText,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      diffRemovedBg: Color.lerp(diffRemovedBg, other.diffRemovedBg, t)!,
      diffRemovedText: Color.lerp(diffRemovedText, other.diffRemovedText, t)!,
      diffAddedBg: Color.lerp(diffAddedBg, other.diffAddedBg, t)!,
      diffAddedText: Color.lerp(diffAddedText, other.diffAddedText, t)!,
    );
  }
}

class AppTheme {
  // Shape lock: cards 20, inputs/controls 14, CTAs 16, pills 999
  static const double radiusCard = 20;
  static const double radiusControl = 14;
  static const double radiusCta = 16;

  static ContinuousRectangleBorder squircle(double radius, {BorderSide side = BorderSide.none}) {
    return ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(radius * 1.4),
      side: side,
    );
  }

  static const TextStyle tabular = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static AppColors colorsOf(BuildContext context) {
    return Theme.of(context).extension<AppColors>() ?? AppColors.dark;
  }

  static ThemeData get lightTheme => _buildTheme(Brightness.light, AppColors.light);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark, AppColors.dark);

  static ThemeData _buildTheme(Brightness brightness, AppColors c) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.background,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.accent,
        onPrimary: c.onAccent,
        secondary: c.accent,
        onSecondary: c.onAccent,
        error: const Color(0xFFEF4444),
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        shape: squircle(radiusCard, side: BorderSide(color: c.border, width: 1)),
      ),
      extensions: [c],
    );
  }
}
