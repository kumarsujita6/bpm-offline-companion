import 'package:flutter_motion_kit/flutter_motion_kit.dart';
import 'package:material_ui/material_ui.dart';

/// Centralized design tokens for Post Office Companion (AMOLED Dark + Crisp Daylight Light).
abstract final class AppColors {
  // Brand signature — restrained Postal Crimson + warm Amber/Gold
  static const Color crimsonLight = Color(0xFFC62828);
  static const Color crimsonDark = Color(0xFFE53935);
  static const Color goldDark = Color(0xFFE8C97A);
  static const Color amberLight = Color(0xFFB45309);
  static const Color amberAccent = Color(0xFFF59E0B);
  static const Color emerald = Color(0xFF22C55E);
  static const Color teal = Color(0xFF0F766E);
  static const Color tealBright = Color(0xFF2DD4BF);
  static const Color royalBlue = Color(0xFF2563EB);
  static const Color royalBlueBright = Color(0xFF60A5FA);

  // AMOLED Dark surfaces
  static const Color darkScaffold = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF0D0E12);
  static const Color darkSurfaceElevated = Color(0xFF14161C);
  static const Color darkSurfaceHigh = Color(0xFF1B1E26);
  static const Color darkText = Color(0xFFF5F5F7);
  static const Color darkTextMuted = Color(0xFFA0A5B5);
  static const Color darkBorder = Color(0x14FFFFFF); // ~8% white
  static const Color darkBorderStrong = Color(0x24FFFFFF); // ~14% white

  // Daylight Light surfaces
  static const Color lightScaffold = Color(0xFFF5F6F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFECEEF2);
  static const Color lightText = Color(0xFF111315);
  static const Color lightTextMuted = Color(0xFF565B64);
  static const Color lightBorder = Color(0x14111315); // ~8% slate
  static const Color lightBorderStrong = Color(0x22111315); // ~13% slate

  static Color border(BuildContext context, {bool strong = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) return strong ? darkBorderStrong : darkBorder;
    return strong ? lightBorderStrong : lightBorder;
  }

  static Color beamAccent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? goldDark : crimsonLight;
  }

  static Color surfaceGlassTint(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? darkSurfaceElevated : lightSurface;
  }
}

abstract final class AppRadii {
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double card = 20.0;
  static const double hero = 24.0;
  static const double sheet = 26.0;
  static const double pill = 999.0;

  static const BorderRadius cardBorder = BorderRadius.all(Radius.circular(card));
  static const BorderRadius heroBorder = BorderRadius.all(Radius.circular(hero));
  static const BorderRadius sheetBorder = BorderRadius.vertical(top: Radius.circular(sheet));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
}

abstract final class AppTypography {
  static const List<FontFeature> tabularFeatures = [FontFeature.tabularFigures()];

  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(fontFeatures: tabularFeatures);
  }
}

abstract final class AppTheme {
  static const _fontFamily = 'NotoSans';
  static const _fontFallback = ['NotoSansOriya'];

  static ThemeData build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final scaffoldBg = isLight ? AppColors.lightScaffold : AppColors.darkScaffold;
    final surface = isLight ? AppColors.lightSurface : AppColors.darkSurfaceElevated;
    final surfaceLow = isLight ? AppColors.lightSurface : AppColors.darkSurface;
    final surfaceHigh = isLight ? AppColors.lightSurfaceHigh : AppColors.darkSurfaceHigh;
    final borderCol = isLight ? AppColors.lightBorder : AppColors.darkBorder;
    final borderStrong = isLight ? AppColors.lightBorderStrong : AppColors.darkBorderStrong;
    final onSurface = isLight ? AppColors.lightText : AppColors.darkText;
    final onSurfaceVariant = isLight ? AppColors.lightTextMuted : AppColors.darkTextMuted;
    final primary = isLight ? AppColors.crimsonLight : AppColors.crimsonDark;
    final secondary = isLight ? AppColors.amberLight : AppColors.goldDark;

    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.crimsonLight,
      secondary: AppColors.amberAccent,
      brightness: brightness,
    );

    final scheme = isLight
        ? baseScheme.copyWith(
            primary: primary,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFFEBEE),
            onPrimaryContainer: const Color(0xFF7F1D1D),
            secondary: secondary,
            secondaryContainer: const Color(0xFFFEF3C7),
            onSecondaryContainer: const Color(0xFF451A03),
            surface: surface,
            surfaceContainerLow: surfaceLow,
            surfaceContainer: const Color(0xFFF1F3F6),
            surfaceContainerHigh: surfaceHigh,
            surfaceContainerHighest: const Color(0xFFE5E7EB),
            outlineVariant: borderCol,
            outline: borderStrong,
            onSurface: onSurface,
            onSurfaceVariant: onSurfaceVariant,
          )
        : baseScheme.copyWith(
            primary: primary,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFF331113),
            onPrimaryContainer: const Color(0xFFFFCDD2),
            secondary: secondary,
            secondaryContainer: const Color(0xFF2B2210),
            onSecondaryContainer: const Color(0xFFF7E4AE),
            surface: surface,
            surfaceContainerLow: surfaceLow,
            surfaceContainer: const Color(0xFF111318),
            surfaceContainerHigh: surfaceHigh,
            surfaceContainerHighest: const Color(0xFF222630),
            outlineVariant: borderCol,
            outline: borderStrong,
            onSurface: onSurface,
            onSurfaceVariant: onSurfaceVariant,
          );

    return ThemeData(
      useMaterial3: true,
      fontFamily: _fontFamily,
      fontFamilyFallback: _fontFallback,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _MotionPageTransitionsBuilder(),
          TargetPlatform.iOS: _MotionPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: onSurface,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.cardBorder,
          side: BorderSide(color: borderCol, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight
            ? const Color(0xFFF9FAFB)
            : Colors.white.withValues(alpha: 0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: BorderSide(color: borderStrong, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: BorderSide(color: borderCol, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          ),
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontFamilyFallback: _fontFallback,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: borderStrong, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          ),
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontFamilyFallback: _fontFallback,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: borderCol, width: 1),
        labelStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          fontWeight: FontWeight.w600,
          color: onSurface,
          fontFeatures: AppTypography.tabularFeatures,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.heroBorder,
          side: BorderSide(color: borderStrong, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isLight ? Colors.white : AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.sheetBorder,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? const Color(0xFF181A20) : const Color(0xFF1F222B),
        contentTextStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderCol, thickness: 1),
    );
  }
}

class _MotionPageTransitionsBuilder extends PageTransitionsBuilder {
  const _MotionPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: MotionCurves.easeOutExpo,
      reverseCurve: MotionCurves.snappyOut,
    );
    return FadeTransition(
      opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.05, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
