import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semantic colour tokens — never use hex literals outside this file.
class AppColors {
  AppColors._();

  // ── Light theme (Teal + Warm Amber, Microsoft 365-inspired) ─────────────
  static const Color primary = Color(0xFF0F7C78);
  static const Color primaryDark = Color(0xFF0B5F5C);
  static const Color primaryLight = Color(0xFF1A9E99);
  static const Color primarySoft = Color(0xFFE0F1F0);
  static const Color primaryBorder = Color(0xFFB5DCD9);

  static const Color background = Color(0xFFF6F9F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFEEF3F3);
  static const Color border = Color(0xFFE3EAE9);

  static const Color textPrimary = Color(0xFF222222);
  static const Color textSecondary = Color(0xFF5A6466);
  static const Color textMuted = Color(0xFF8C9799);

  static const Color success = Color(0xFF16A36A);
  static const Color successSoft = Color(0xFFE6F6EF);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFBBF24);
  static const Color warningSoft = Color(0xFFFFF8E8);
  static const Color warningBorder = Color(0xFFFDE68A);

  static const Color danger = Color(0xFFDC4C4C);
  static const Color dangerSoft = Color(0xFFFEEEEE);
  static const Color dangerBorder = Color(0xFFFECACA);

  // ── Dark theme ───────────────────────────────────────────────────────────
  static const Color darkPrimary = Color(0xFF3FB8B3);
  static const Color darkPrimarySoft = Color(0xFF123231);
  static const Color darkPrimaryBorder = Color(0xFF1E5452);

  static const Color darkBackground = Color(0xFF111318);
  static const Color darkSurface = Color(0xFF1C2028);
  static const Color darkSurfaceSubtle = Color(0xFF232833);
  static const Color darkBorder = Color(0xFF303540);

  static const Color darkTextPrimary = Color(0xFFF4F5F7);
  static const Color darkTextSecondary = Color(0xFFA0A6B4);
  static const Color darkTextMuted = Color(0xFF6B7280);

  static const Color darkSuccess = Color(0xFF34D39A);
  static const Color darkSuccessSoft = Color(0xFF0D2E22);

  static const Color darkWarning = Color(0xFFF6C65A);
  static const Color darkWarningSoft = Color(0xFF2A2210);

  static const Color darkDanger = Color(0xFFFF6B6B);
  static const Color darkDangerSoft = Color(0xFF2D1515);
}

/// Design tokens for spacing, radii and durations.
class AppTokens {
  AppTokens._();

  // Spacing
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  // Radii
  static const double radiusSm = 6;
  static const double radiusMd = 10;
  static const double radiusLg = 14;
  static const double radiusXl = 20;

  // Animation durations
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);

  // Desktop breakpoint
  static const double desktopBreakpoint = 800;

  // Icon sizes
  static const double iconSm = 16;
  static const double iconMd = 20;
  static const double iconLg = 24;

  // Nav bar height
  static const double navBarHeight = 64;
}

class AppTheme {
  AppTheme._();

  static TextTheme _textTheme(Color primary, Color secondary, Color muted) {
    final base = GoogleFonts.plusJakartaSansTextTheme();
    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      headlineLarge: GoogleFonts.plusJakartaSans(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: primary,
        letterSpacing: -0.5,
      ),
      headlineMedium: GoogleFonts.plusJakartaSans(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: primary,
        letterSpacing: -0.5,
      ),
      headlineSmall: GoogleFonts.plusJakartaSans(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: primary,
        letterSpacing: -0.3,
      ),
      titleLarge: GoogleFonts.plusJakartaSans(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: primary,
        letterSpacing: -0.2,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      titleSmall: GoogleFonts.plusJakartaSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: secondary,
        letterSpacing: 0.1,
      ),
      bodyLarge: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: primary,
      ),
      bodyMedium: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: secondary,
      ),
      bodySmall: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: muted,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      labelMedium: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      labelSmall: GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: muted,
        letterSpacing: 0.2,
      ),
    );
  }

  static ThemeData light() {
    final cs = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.danger,
      onError: Colors.white,
      surfaceContainerHighest: AppColors.surfaceSubtle,
    );

    return _buildTheme(
      cs: cs,
      scaffoldBg: AppColors.background,
      surfaceColor: AppColors.surface,
      surfaceSubtle: AppColors.surfaceSubtle,
      border: AppColors.border,
      primary: AppColors.primary,
      primarySoft: AppColors.primarySoft,
      primaryBorder: AppColors.primaryBorder,
      textPrimary: AppColors.textPrimary,
      textSecondary: AppColors.textSecondary,
      textMuted: AppColors.textMuted,
      textTheme: _textTheme(
        AppColors.textPrimary,
        AppColors.textSecondary,
        AppColors.textMuted,
      ),
      navIndicator: AppColors.primarySoft,
    );
  }

  static ThemeData dark() {
    final cs = ColorScheme.fromSeed(
      seedColor: AppColors.darkPrimary,
      brightness: Brightness.dark,
      primary: AppColors.darkPrimary,
      onPrimary: AppColors.darkBackground,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkTextPrimary,
      error: AppColors.darkDanger,
      onError: Colors.white,
      surfaceContainerHighest: AppColors.darkSurfaceSubtle,
    );

    return _buildTheme(
      cs: cs,
      scaffoldBg: AppColors.darkBackground,
      surfaceColor: AppColors.darkSurface,
      surfaceSubtle: AppColors.darkSurfaceSubtle,
      border: AppColors.darkBorder,
      primary: AppColors.darkPrimary,
      primarySoft: AppColors.darkPrimarySoft,
      primaryBorder: AppColors.darkPrimaryBorder,
      textPrimary: AppColors.darkTextPrimary,
      textSecondary: AppColors.darkTextSecondary,
      textMuted: AppColors.darkTextMuted,
      textTheme: _textTheme(
        AppColors.darkTextPrimary,
        AppColors.darkTextSecondary,
        AppColors.darkTextMuted,
      ),
      navIndicator: AppColors.darkPrimarySoft,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme cs,
    required Color scaffoldBg,
    required Color surfaceColor,
    required Color surfaceSubtle,
    required Color border,
    required Color primary,
    required Color primarySoft,
    required Color primaryBorder,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
    required TextTheme textTheme,
    required Color navIndicator,
  }) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: scaffoldBg,
      dividerColor: border,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: textPrimary,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: cs.error),
        ),
        labelStyle: GoogleFonts.inter(fontSize: 13, color: textSecondary),
        hintStyle: GoogleFonts.inter(fontSize: 14, color: textMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: cs.onPrimary,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(44, 44),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceColor,
        indicatorColor: navIndicator,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.plusJakartaSans(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : textPrimary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? primary : textSecondary,
          );
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(cs.onPrimary),
        side: BorderSide(color: textMuted, width: 1.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: textPrimary,
        contentTextStyle: GoogleFonts.inter(
          fontSize: 13,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        ),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        contentTextStyle: GoogleFonts.inter(
          fontSize: 14,
          color: textSecondary,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceColor,
        selectedColor: primarySoft,
        side: BorderSide(color: border),
        labelStyle: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: surfaceColor,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
        subtitleTextStyle: GoogleFonts.inter(
          fontSize: 12,
          color: textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primarySoft;
          return surfaceSubtle;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryBorder;
          return border;
        }),
      ),
    );
  }
}

/// Context extension for easy access to theme-aware colours.
extension AppThemeContext on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get clrPrimary =>
      isDark ? AppColors.darkPrimary : AppColors.primary;
  Color get clrPrimarySoft =>
      isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft;
  Color get clrPrimaryBorder =>
      isDark ? AppColors.darkPrimaryBorder : AppColors.primaryBorder;
  Color get clrBackground =>
      isDark ? AppColors.darkBackground : AppColors.background;
  Color get clrSurface =>
      isDark ? AppColors.darkSurface : AppColors.surface;
  Color get clrSurfaceSubtle =>
      isDark ? AppColors.darkSurfaceSubtle : AppColors.surfaceSubtle;
  Color get clrBorder => isDark ? AppColors.darkBorder : AppColors.border;
  Color get clrTextPrimary =>
      isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
  Color get clrTextSecondary =>
      isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
  Color get clrTextMuted =>
      isDark ? AppColors.darkTextMuted : AppColors.textMuted;
  Color get clrSuccess =>
      isDark ? AppColors.darkSuccess : AppColors.success;
  Color get clrSuccessSoft =>
      isDark ? AppColors.darkSuccessSoft : AppColors.successSoft;
  Color get clrWarning =>
      isDark ? AppColors.darkWarning : AppColors.warning;
  Color get clrWarningSoft =>
      isDark ? AppColors.darkWarningSoft : AppColors.warningSoft;
  Color get clrWarningBorder =>
      isDark ? AppColors.darkWarningSoft : AppColors.warningBorder;
  Color get clrDanger =>
      isDark ? AppColors.darkDanger : AppColors.danger;
  Color get clrDangerSoft =>
      isDark ? AppColors.darkDangerSoft : AppColors.dangerSoft;
  Color get clrDangerBorder =>
      isDark ? AppColors.darkDangerSoft : AppColors.dangerBorder;
}
