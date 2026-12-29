import 'package:flutter_motion_kit/flutter_motion_kit.dart';
import 'package:material_ui/material_ui.dart';

/// Centralized high-contrast design tokens for Post Office Companion
/// (Solid AMOLED Dark + Crisp Daylight Light — zero milky glass glare).
abstract final class AppColors {
  // Brand signature — restrained Postal Crimson + razor-sharp warm Gold
  static const Color crimsonLight = Color(0xFFC62828);
  static const Color crimsonDark = Color(0xFFE04842);
  static const Color crimsonPill = Color(0xFFC8322B);
  static const Color goldDark = Color(0xFFFBBF24);
  static const Color amberLight = Color(0xFFB45309);
  static const Color amberAccent = Color(0xFFF59E0B);
  static const Color emerald = Color(0xFF22C55E);
  static const Color teal = Color(0xFF0F766E);
  static const Color tealBright = Color(0xFF2DD4BF);
  static const Color royalBlue = Color(0xFF2563EB);
  static const Color royalBlueBright = Color(0xFF60A5FA);

  // AMOLED Dark solid elevated surfaces
  static const Color darkScaffold = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF14171F); // sheets / sticky bars / dialogs
  static const Color darkSurfaceCard = Color(0xFF111318); // primary card surface
  static const Color darkHeroCard = Color(0xFF14161D); // customer summary / hero result
  static const Color darkSurfaceElevated = Color(0xFF191C24); // inputs, pill tracks, unselected chips
  static const Color darkSurfaceHigh = Color(0xFF2A2F3D); // active neutral pill
  static const Color darkText = Color(0xFFF5F7FA);
  static const Color darkTextMuted = Color(0xFF9AA3B5);
  static const Color darkHint = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0x1AFFFFFF); // crisp 10% white
  static const Color darkBorderStrong = Color(0xFF2D3342); // visible input/control border
  static const Color darkChipBorder = Color(0xFF2A303E);
  static const Color darkChipText = Color(0xFFCBD5E1);
  static const Color darkChipSelectedBg = Color(0xFF2B1416);
  static const Color darkChipSelectedBorder = Color(0xFFE04842);
  static const Color darkChipSelectedText = Color(0xFFFEE2E2);
  static const Color darkPillInactiveText = Color(0xFFA1A8B8);

  // Daylight Light crisp solid surfaces
  static const Color lightScaffold = Color(0xFFF3F5F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFF1F3F6);
  static const Color lightTrack = Color(0xFFE6E9EF);
  static const Color lightSurfaceHigh = Color(0xFFE2E8F0);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightTextMuted = Color(0xFF475569);
  static const Color lightHint = Color(0xFF64748B);
  static const Color lightBorder = Color(0x140F172A); // 8% slate
  static const Color lightBorderStrong = Color(0xFFCBD5E1);
  static const Color lightChipBorder = Color(0xFFD5DBE5);
  static const Color lightChipText = Color(0xFF334155);
  static const Color lightChipSelectedBg = Color(0xFFFDECEC);
  static const Color lightChipSelectedBorder = Color(0xFFE04842);
  static const Color lightChipSelectedText = Color(0xFFB91C1C);
  static const Color lightPillInactiveText = Color(0xFF475569);

  static const List<BoxShadow> lightCardShadow = [
    BoxShadow(
      color: Color(0x0D0F172A), // alpha 0.05
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ];

  static Color cardSurface(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? darkSurfaceCard : lightSurface;
  }

  static Color innerSurface(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? darkSurfaceElevated : lightSurfaceElevated;
  }

  static Color sheetSurface(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? darkSurface : lightSurface;
  }

  static Color border(BuildContext context, {bool strong = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) return strong ? darkBorderStrong : darkBorder;
    return strong ? lightBorderStrong : lightBorder;
  }

  static Color beamAccent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? goldDark : crimsonLight;
  }

  static Color accentHighlight(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? goldDark : crimsonLight;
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
    final surface = isLight ? AppColors.lightSurface : AppColors.darkSurfaceCard;
    final surfaceLow = isLight ? AppColors.lightSurface : AppColors.darkSurface;
    final surfaceElevated =
        isLight ? AppColors.lightSurfaceElevated : AppColors.darkSurfaceElevated;
    final surfaceHigh = isLight ? AppColors.lightSurfaceHigh : AppColors.darkSurfaceHigh;
    final borderCol = isLight ? AppColors.lightBorder : AppColors.darkBorder;
    final borderStrong = isLight ? AppColors.lightBorderStrong : AppColors.darkBorderStrong;
    final onSurface = isLight ? AppColors.lightText : AppColors.darkText;
    final onSurfaceVariant = isLight ? AppColors.lightTextMuted : AppColors.darkTextMuted;
    final hintColor = isLight ? AppColors.lightHint : AppColors.darkHint;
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
            primaryContainer: AppColors.lightChipSelectedBg,
            onPrimaryContainer: const Color(0xFF991B1B),
            secondary: secondary,
            secondaryContainer: const Color(0xFFFEF3C7),
            onSecondaryContainer: const Color(0xFF451A03),
            surface: surface,
            surfaceContainerLow: surfaceLow,
            surfaceContainer: surfaceElevated,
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
            primaryContainer: AppColors.darkChipSelectedBg,
            onPrimaryContainer: AppColors.darkChipSelectedText,
            secondary: secondary,
            secondaryContainer: const Color(0xFF2B2210),
            onSecondaryContainer: const Color(0xFFFDE68A),
            surface: surface,
            surfaceContainerLow: surfaceLow,
            surfaceContainer: surfaceElevated,
            surfaceContainerHigh: surfaceHigh,
            surfaceContainerHighest: const Color(0xFF252A36),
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
          TargetPlatform.android: _OpaqueSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: _OpaqueSlidePageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 4,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: onSurface,
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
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
        fillColor: surfaceElevated,
        labelStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: hintColor,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: isLight ? const Color(0xFFB91C1C) : const Color(0xFFFCA5A5),
          fontWeight: FontWeight.w700,
        ),
        hintStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: hintColor,
        ),
        helperStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: hintColor,
          fontSize: 11.5,
        ),
        prefixIconColor: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
        suffixIconColor: isLight ? const Color(0xFF475569) : const Color(0xFFE2E8F0),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: BorderSide(color: borderStrong, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: BorderSide(color: borderStrong, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
          borderSide: const BorderSide(color: Color(0xFFE04842), width: 1.5),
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
        backgroundColor: surfaceElevated,
        shape: const StadiumBorder(),
        side: BorderSide(
          color: isLight ? AppColors.lightChipBorder : AppColors.darkChipBorder,
          width: 1,
        ),
        iconTheme: IconThemeData(
          color: isLight ? AppColors.lightChipText : AppColors.darkChipText,
          size: 16,
        ),
        labelStyle: TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          fontWeight: FontWeight.w600,
          color: isLight ? AppColors.lightChipText : AppColors.darkChipText,
          fontFeatures: AppTypography.tabularFeatures,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.heroBorder,
          side: BorderSide(color: borderStrong, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.sheetBorder,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? const Color(0xFF0F172A) : const Color(0xFF1E222D),
        contentTextStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontFamilyFallback: _fontFallback,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.14),
            width: 1,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderCol, thickness: 1),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return isLight ? AppColors.lightBorderStrong : AppColors.darkBorderStrong;
        }),
      ),
    );
  }
}

/// Crisp opaque horizontal slide transition (zero translucent screen bleed-through).
class _OpaqueSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _OpaqueSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildOpaqueSlideTransition(
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// Shared opaque slide builder used by both [AppTheme] and [AppPageRoute].
/// Incoming and outgoing screens stay 100% opaque so content never overlaps translucently.
Widget buildOpaqueSlideTransition({
  required BuildContext context,
  required Animation<double> animation,
  required Animation<double> secondaryAnimation,
  required Widget child,
}) {
  if (MediaQuery.disableAnimationsOf(context)) return child;

  final primary = CurvedAnimation(
    parent: animation,
    curve: MotionCurves.easeOutExpo,
    reverseCurve: MotionCurves.snappyOut,
  );
  final secondary = CurvedAnimation(
    parent: secondaryAnimation,
    curve: MotionCurves.easeOutExpo,
    reverseCurve: MotionCurves.snappyOut,
  );

  final bg = Theme.of(context).scaffoldBackgroundColor;

  return SlideTransition(
    position: Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.18, 0),
    ).animate(secondary),
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(1.0, 0),
        end: Offset.zero,
      ).animate(primary),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          boxShadow: animation.status == AnimationStatus.completed
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(-4, 0),
                  ),
                ],
        ),
        child: child,
      ),
    ),
  );
}
