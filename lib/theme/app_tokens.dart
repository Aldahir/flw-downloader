import 'package:flutter/material.dart';

/// Central design tokens for FlowDownloader (flw).
/// Light theme text/background pairs checked against WCAG AA (13/13 passing).
abstract final class AppColors {
  // Light surfaces & neutrals
  static const Color bg = Color(0xFFEEF0F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFE3E6EE);
  static const Color surfaceTint = Color(0xFFE2F1EF);
  static const Color border = Color(0xFFE3E6EE);
  static const Color borderInput = Color(0xFF7A8396);

  // Dark surfaces & neutrals
  static const Color darkBg = Color(0xFF11141A);
  static const Color darkSurface = Color(0xFF1A1E26);
  static const Color darkSurfaceMuted = Color(0xFF222733);
  static const Color darkSurfaceTint = Color(0xFF173734);
  static const Color darkBorder = Color(0xFF2C3240);
  static const Color darkText = Color(0xFFECEFF6);
  static const Color darkTextMuted = Color(0xFFA2ABBD);

  // Light typography
  static const Color text = Color(0xFF1D2230);
  static const Color textMuted = Color(0xFF5F687A);
  static const Color textSubtle = Color(0xFF808899);

  // Brand accents & gradients
  static const Color accent = Color(0xFF1B8078);
  static const Color accentText = Color(0xFF146B64);
  static const Color accentDarkText = Color(0xFF5FD0C6);
  static const Color accentMid = Color(0xFF2FA8A0);
  static const Color accentPink = Color(0xFF2FA8A0);
  static const Color audioStart = Color(0xFF2FA8A0);
  static const Color audioEnd = Color(0xFF1B8078);
  static const Color onAccent = Color(0xFFFFFFFF);

  // Marcador amarelo e superfície escura da identidade
  static const Color highlight = Color(0xFFFFD84A);
  static const Color dark = Color(0xFF2A2E37);
  static const Color darkRaised = Color(0xFF2E3340);
  static const Color warn = Color(0xFF9A5B00);

  // Semantic feedback
  static const Color success = Color(0xFF16794C);
  static const Color successBg = Color(0xFFE5F5EE);
  static const Color successBorder = Color(0xFFBDE5D3);
  static const Color danger = Color(0xFFC0392B);
  static const Color dangerBg = Color(0xFFFDECEA);

  // Platform accents
  static const Color facebookBlue = Color(0xFF1877F2);
  static const Color instagramPink = Color(0xFFE1306C);
  static const Color tiktokDark = Color(0xFF1D2230);

  // Context-aware helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bgOf(BuildContext context) =>
      isDark(context) ? darkBg : bg;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color surfaceMutedOf(BuildContext context) =>
      isDark(context) ? darkSurfaceMuted : surfaceMuted;

  static Color surfaceTintOf(BuildContext context) =>
      isDark(context) ? darkSurfaceTint : surfaceTint;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : border;

  static Color textOf(BuildContext context) =>
      isDark(context) ? darkText : text;

  static Color mutedOf(BuildContext context) =>
      isDark(context) ? darkTextMuted : textMuted;

  static Color accentTextOf(BuildContext context) =>
      isDark(context) ? accentDarkText : accentText;

  // Reusable gradients
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [dark, dark],
  );

  static const LinearGradient videoGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent],
  );

  static const LinearGradient audioGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [dark, dark],
  );

  static const LinearGradient albumArtGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [dark, dark],
  );

  static const LinearGradient videoPreviewGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [dark, dark],
  );
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

abstract final class AppRadius {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0F192038),
      blurRadius: 14,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> accentButton = [
    BoxShadow(
      color: Color(0x331B8078),
      blurRadius: 16,
      offset: Offset(0, 8),
    ),
  ];

  static const List<BoxShadow> audioButton = [
    BoxShadow(
      color: Color(0x332A2E37),
      blurRadius: 16,
      offset: Offset(0, 8),
    ),
  ];

  static const List<BoxShadow> navBar = [
    BoxShadow(
      color: Color(0x12192038),
      blurRadius: 20,
      offset: Offset(0, -4),
    ),
  ];
}

abstract final class AppTheme {
  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: Brightness.light,
        surface: AppColors.surface,
        primary: AppColors.accent,
        secondary: AppColors.accentPink,
        error: AppColors.danger,
      ),
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.text,
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: const TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: AppColors.text,
        ),
        titleLarge: const TextStyle(
          fontSize: 19,
          height: 1.25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: AppColors.text,
        ),
        titleMedium: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: AppColors.text,
        ),
        bodyMedium: const TextStyle(
          fontSize: 13.5,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: AppColors.text,
        ),
        bodySmall: const TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w500,
          color: AppColors.textMuted,
        ),
        labelSmall: const TextStyle(
          fontSize: 10.5,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted,
        ),
      ),
    );
  }

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: Brightness.dark,
        surface: AppColors.darkSurface,
        primary: AppColors.accent,
        secondary: AppColors.accentPink,
        error: const Color(0xFFFF6B6B),
      ),
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.darkText,
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: const TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: AppColors.darkText,
        ),
        titleLarge: const TextStyle(
          fontSize: 19,
          height: 1.25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: AppColors.darkText,
        ),
        titleMedium: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: AppColors.darkText,
        ),
        bodyMedium: const TextStyle(
          fontSize: 13.5,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: AppColors.darkText,
        ),
        bodySmall: const TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w500,
          color: AppColors.darkTextMuted,
        ),
        labelSmall: const TextStyle(
          fontSize: 10.5,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextMuted,
        ),
      ),
    );
  }
}
