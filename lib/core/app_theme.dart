import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Token warna terkalibrasi WCAG AA untuk Light dan Dark Mode ZieSocial.
class AppColorPalette {
  final bool isDark;
  final Color pageBackground;
  final Color surface;
  final Color surfaceSecondary;
  final Color border;
  final Color dividerSubtle;
  final Color accent;
  final Color accentButton;
  final Color chatAccent;
  final Color textPrimary;
  final Color textBody;
  final Color textSecondary;
  final Color iconMuted;
  final Color handleBar;
  final Color avatarBg;
  final Color unreadTileBg;
  final Color capsuleBg;
  final Color capsuleBorder;
  final Color peerBubbleBg;
  final Color peerInnerBg;
  final Color danger;
  final Color dangerBorder;
  final Color onlineBadgeBg;
  final Color onlineBadgeText;

  const AppColorPalette({
    required this.isDark,
    required this.pageBackground,
    required this.surface,
    required this.surfaceSecondary,
    required this.border,
    required this.dividerSubtle,
    required this.accent,
    required this.accentButton,
    required this.chatAccent,
    required this.textPrimary,
    required this.textBody,
    required this.textSecondary,
    required this.iconMuted,
    required this.handleBar,
    required this.avatarBg,
    required this.unreadTileBg,
    required this.capsuleBg,
    required this.capsuleBorder,
    required this.peerBubbleBg,
    required this.peerInnerBg,
    required this.danger,
    required this.dangerBorder,
    required this.onlineBadgeBg,
    required this.onlineBadgeText,
  });
}

// Definisi palet warna Light dan Dark Mode serta helper akses dari BuildContext.
class AppColors {
  AppColors._();

  // Palet warna untuk tema terang.
  static const AppColorPalette light = AppColorPalette(
    isDark: false,
    pageBackground: Color(0xFFF8F9FC),
    surface: Colors.white,
    surfaceSecondary: Color(0xFFF1F2F6),
    border: Color(0xFFE5E7EB),
    dividerSubtle: Color(0xFFEDEEF2),
    accent: Color(0xFF4F46E5),
    accentButton: Color(0xFF4F46E5),
    chatAccent: Color(0xFF6C5CE7),
    textPrimary: Color(0xFF1F2937),
    textBody: Color(0xFF374151),
    textSecondary: Color(0xFF6B7280),
    iconMuted: Color(0xFF64748B),
    handleBar: Color(0xFFD1D5DB),
    avatarBg: Color(0xFFE9EDF5),
    unreadTileBg: Color(0xFFF3F4FF),
    capsuleBg: Colors.white,
    capsuleBorder: Color(0xFFE5E7EB),
    peerBubbleBg: Colors.white,
    peerInnerBg: Color(0xFFF4F5F9),
    danger: Color(0xFFDC2626),
    dangerBorder: Color(0xFFFECACA),
    onlineBadgeBg: Color(0xFFE8F5E9),
    onlineBadgeText: Color(0xFF2E7D32),
  );

  // Palet warna untuk tema gelap.
  static const AppColorPalette dark = AppColorPalette(
    isDark: true,
    pageBackground: Color(0xFF0E1117),
    surface: Color(0xFF161B22),
    surfaceSecondary: Color(0xFF1F2630),
    border: Color(0xFF2B3340),
    dividerSubtle: Color(0xFF242C38),
    accent: Color(0xFF8175F8),
    accentButton: Color(0xFF6355E8),
    chatAccent: Color(0xFF6355E8),
    textPrimary: Color(0xFFF3F4F6),
    textBody: Color(0xFFE5E7EB),
    textSecondary: Color(0xFF9CA3AF),
    iconMuted: Color(0xFF9CA3AF),
    handleBar: Color(0xFF3E4756),
    avatarBg: Color(0xFF252D3A),
    unreadTileBg: Color(0xFF1B2136),
    capsuleBg: Color(0xFF1C222D),
    capsuleBorder: Color(0xFF2E3746),
    peerBubbleBg: Color(0xFF1F2630),
    peerInnerBg: Color(0xFF161B22),
    danger: Color(0xFFF87171),
    dangerBorder: Color(0xFF5C262B),
    onlineBadgeBg: Color(0xFF132D23),
    onlineBadgeText: Color(0xFF34D399),
  );

  // Mengambil palet warna aktif sesuai brightness tema saat ini.
  static AppColorPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

// Pembangun ThemeData Material 3 untuk Light dan Dark Mode aplikasi.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _buildTheme(AppColors.light);
  static ThemeData get dark => _buildTheme(AppColors.dark);

  // Merakit ThemeData lengkap dari palet warna yang dipilih.
  static ThemeData _buildTheme(AppColorPalette c) {
    final brightness = c.isDark ? Brightness.dark : Brightness.light;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4F46E5),
      brightness: brightness,
    );

    final colorScheme = baseScheme.copyWith(
      primary: c.accent,
      onPrimary: Colors.white,
      surface: c.surface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      outline: c.border,
      outlineVariant: c.dividerSubtle,
      surfaceContainerHighest: c.surfaceSecondary,
      error: c.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.pageBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        iconTheme: IconThemeData(color: c.textPrimary),
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        systemOverlayStyle: c.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.border, width: c.isDark ? 1 : 0.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          color: c.textBody,
          fontSize: 14,
          height: 1.4,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.dividerSubtle,
        thickness: 1,
        space: 1,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: c.textPrimary, fontSize: 14),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.isDark
            ? c.surfaceSecondary
            : const Color(0xFF1F2937),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: c.textSecondary, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
      ),
    );
  }
}
