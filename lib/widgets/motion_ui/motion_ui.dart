import 'package:flutter/services.dart';
import 'package:flutter_motion_kit/flutter_motion_kit.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

export 'package:flutter_motion_kit/flutter_motion_kit.dart';

/// Subtle static ambient backdrop behind frosted [LiquidGlassSurface] panels so
/// blur refraction reads with rich depth on AMOLED black and daylight white
/// without any idle animation cost.
class AppAmbientBackdrop extends StatelessWidget {
  const AppAmbientBackdrop({
    super.key,
    required this.child,
    this.accentColor,
  });

  final Widget child;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryGlow = accentColor ?? (isDark ? AppColors.crimsonDark : AppColors.crimsonLight);
    final secondaryGlow = isDark ? AppColors.goldDark : const Color(0xFF0F766E);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkScaffold : AppColors.lightScaffold,
        gradient: RadialGradient(
          center: const Alignment(-0.75, -0.95),
          radius: 1.15,
          colors: [
            primaryGlow.withValues(alpha: isDark ? 0.15 : 0.08),
            Colors.transparent,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.95, -0.25),
            radius: 1.0,
            colors: [
              secondaryGlow.withValues(alpha: isDark ? 0.10 : 0.05),
              Colors.transparent,
            ],
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: child,
        ),
      ),
    );
  }
}

/// Standardized frosted glass panel wrapping [LiquidGlassSurface].
///
/// Defaults to `grouped: true` so sibling cards inside a [BackdropGroup] share
/// a single backdrop blur pass.
class AppGlassCard extends StatelessWidget {
  const AppGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = AppRadii.cardBorder,
    this.blurSigma = 18.0,
    this.grouped = true,
    this.tintColor,
    this.tintOpacity,
    this.borderColor,
    this.borderWidth = 1.0,
    this.chromaticEdge = false,
    this.interactiveGlare = false,
    this.shadows,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final double blurSigma;
  final bool grouped;
  final Color? tintColor;
  final double? tintOpacity;
  final Color? borderColor;
  final double borderWidth;
  final bool chromaticEdge;
  final bool interactiveGlare;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LiquidGlassSurface(
      borderRadius: borderRadius,
      blurSigma: blurSigma,
      grouped: grouped,
      padding: padding,
      tintColor: tintColor ?? (isDark ? AppColors.darkSurfaceElevated : Colors.white),
      tintOpacity: tintOpacity ?? (isDark ? 0.62 : 0.78),
      borderColor: borderColor ?? (isDark ? AppColors.darkBorderStrong : AppColors.lightBorder),
      borderWidth: borderWidth,
      chromaticEdge: chromaticEdge,
      interactiveGlare: interactiveGlare,
      shadows: shadows ?? (isDark ? const [] : [
        BoxShadow(
          color: const Color(0xFF0F1117).withValues(alpha: 0.06),
          blurRadius: 18,
          spreadRadius: -4,
          offset: const Offset(0, 8),
        ),
      ]),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

/// Hero calculation card combining one-shot [BorderBeam], [LiquidGlassSurface],
/// and a rolling tabular-figure [MotionNumberFlow] display.
class AppHeroMetricCard extends StatelessWidget {
  const AppHeroMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.formattedValue,
    this.triggerKey,
    this.subtitle,
    this.accentColor,
    this.beamColor,
    this.grouped = true,
    this.trailing,
    this.footer,
    this.uppercaseLabel = true,
  });

  final String label;
  final num value;
  final String formattedValue;
  final Object? triggerKey;
  final String? subtitle;
  final Color? accentColor;
  final Color? beamColor;
  final bool grouped;
  final Widget? trailing;
  final Widget? footer;
  final bool uppercaseLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? cs.primary;
    final beam = beamColor ?? (isDark ? AppColors.goldDark : accent);

    return BorderBeam(
      borderRadius: AppRadii.heroBorder,
      beamColor: beam,
      strokeWidth: 1.35,
      loop: false,
      triggerKey: triggerKey ?? formattedValue,
      child: LiquidGlassSurface(
        borderRadius: AppRadii.heroBorder,
        blurSigma: 20,
        grouped: grouped,
        padding: const EdgeInsets.all(18),
        tintColor: isDark ? const Color(0xFF13151B) : Colors.white,
        tintOpacity: isDark ? 0.72 : 0.86,
        borderColor: accent.withValues(alpha: isDark ? 0.35 : 0.28),
        chromaticEdge: isDark,
        interactiveGlare: false,
        shadows: isDark
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.14),
                  blurRadius: 28,
                  spreadRadius: -8,
                  offset: const Offset(0, 12),
                ),
              ]
            : [
                BoxShadow(
                  color: accent.withValues(alpha: 0.10),
                  blurRadius: 22,
                  spreadRadius: -6,
                  offset: const Offset(0, 10),
                ),
              ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    uppercaseLabel ? label.toUpperCase() : label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                      letterSpacing: uppercaseLabel ? 0.9 : 0.1,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 6),
            AppCurrencyFlow(
              value: value,
              formattedText: formattedValue,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: cs.onSurface,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: AppTypography.tabular(
                  theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: 12),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Safe rolling currency / numeric counter enforcing tabular figures and scaling
/// down inside tight widths so large Indian currency strings never overflow.
class AppCurrencyFlow extends StatelessWidget {
  const AppCurrencyFlow({
    super.key,
    required this.value,
    required this.formattedText,
    this.style,
    this.alignment = Alignment.centerLeft,
    this.duration = const Duration(milliseconds: 360),
    this.enableFadeMask = false,
  });

  final num value;
  final String formattedText;
  final TextStyle? style;
  final Alignment alignment;
  final Duration duration;
  final bool enableFadeMask;

  /// Parses an Indian-formatted currency string like `₹1,53,120.50` into a numeric value.
  static double parseNumeric(String formatted) {
    final cleaned = formatted.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: MotionNumberFlow(
        value: value,
        formattedText: formattedText,
        duration: duration,
        enableFadeMask: enableFadeMask,
        style: AppTypography.tabular(style),
      ),
    );
  }
}

/// Interactive tactile tile combining [SpotlightCard] and [SpringPress]
/// without nested button gesture-arena conflicts.
class AppSpotlightTile extends StatelessWidget {
  const AppSpotlightTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius = AppRadii.cardBorder,
    this.spotlightColor,
    this.pressedScale = 0.975,
    this.grouped = true,
    this.padding = const EdgeInsets.all(14),
    this.borderColor,
    this.tintColor,
    this.tintOpacity,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final Color? spotlightColor;
  final double pressedScale;
  final bool grouped;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? tintColor;
  final double? tintOpacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = SpotlightCard(
      borderRadius: borderRadius,
      spotlightColor: spotlightColor ?? (isDark ? AppColors.goldDark : AppColors.crimsonLight),
      radius: 150,
      maxAlpha: isDark ? 0.14 : 0.08,
      child: AppGlassCard(
        padding: padding,
        borderRadius: borderRadius,
        grouped: grouped,
        tintColor: tintColor,
        tintOpacity: tintOpacity,
        borderColor: borderColor,
        child: child,
      ),
    );

    if (onTap == null && onLongPress == null) return card;

    return SpringPress(
      onTap: onTap,
      onLongPress: onLongPress,
      pressedScale: pressedScale,
      child: card,
    );
  }
}

/// Tactile primary / tonal / outlined action button driven by [SpringPress].
/// Enforces a minimum 48dp touch target without fighting nested button gestures.
class AppActionButton extends StatelessWidget {
  const AppActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.isPrimary = true,
    this.minHeight = 48.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final bool isPrimary;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final enabled = onPressed != null;

    final Color bg;
    final Color fg;
    final Border? border;
    if (isPrimary) {
      bg = backgroundColor ?? cs.primary;
      fg = foregroundColor ?? cs.onPrimary;
      border = borderColor != null ? Border.all(color: borderColor!, width: 1) : null;
    } else {
      bg = backgroundColor ??
          (isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.04));
      fg = foregroundColor ?? cs.onSurface;
      border = Border.all(
        color: borderColor ?? AppColors.border(context, strong: true),
        width: 1,
      );
    }

    final visual = Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: border,
          ),
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  IconTheme(
                    data: IconThemeData(color: fg, size: 18),
                    child: icon!,
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: SpringPress(
        onTap: onPressed,
        pressedScale: 0.96,
        child: visual,
      ),
    );
  }
}

/// Tactile circular glass/surface icon button wrapping [SpringPress] and optional
/// [MorphIcon] state swaps. Enforces a comfortable 44–48dp hit target.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.stateKey,
    this.color,
    this.backgroundColor,
    this.showBadge = false,
    this.size = 44.0,
    this.iconSize = 20.0,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final Object? stateKey;
  final Color? color;
  final Color? backgroundColor;
  final bool showBadge;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = color ?? cs.onSurface;
    final bg = backgroundColor ??
        (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.9));

    final glyph = stateKey == null
        ? Icon(icon, size: iconSize, color: iconColor)
        : MorphIcon(
            icon: icon,
            stateKey: stateKey!,
            size: iconSize,
            color: iconColor,
          );

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        enabled: onPressed != null,
        child: SpringPress(
          onTap: onPressed,
          pressedScale: 0.91,
          child: Opacity(
            opacity: onPressed != null ? 1.0 : 0.45,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.border(context, strong: true),
                      width: 1,
                    ),
                  ),
                  child: glyph,
                ),
                if (showBadge)
                  Positioned(
                    right: 1,
                    top: 1,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.amberAccent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? AppColors.darkScaffold : AppColors.lightScaffold,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp section header label with subtle letter spacing.
class AppSectionLabel extends StatelessWidget {
  const AppSectionLabel(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = Text(
      label.toUpperCase(),
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 1.05,
        color: cs.onSurfaceVariant,
      ),
    );
    if (trailing == null) return text;
    return Row(
      children: [
        Expanded(child: text),
        trailing!,
      ],
    );
  }
}

/// Crisp theme-aware page transition using [MotionCurves.easeOutExpo] and
/// [MotionCurves.snappyOut]. Honors `MediaQuery.disableAnimationsOf(context)`.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  AppPageRoute({
    required WidgetBuilder builder,
    super.settings,
  }) : super(
          transitionDuration: const Duration(milliseconds: 280),
          reverseTransitionDuration: const Duration(milliseconds: 210),
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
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
                  begin: const Offset(0.06, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Displays a frosted [LiquidGlassSurface] modal bottom sheet with crisp spring timing
/// and a clean handle bar.
Future<T?> showAppGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.65 : 0.35),
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 210),
      curve: MotionCurves.easeOutExpo,
      reverseCurve: MotionCurves.snappyOut,
    ),
    builder: (ctx) {
      final disableAnim = MediaQuery.disableAnimationsOf(ctx);
      final isDarkCtx = Theme.of(ctx).brightness == Brightness.dark;
      final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

      final content = LiquidGlassSurface(
        borderRadius: AppRadii.sheetBorder,
        blurSigma: disableAnim ? 0 : 24,
        grouped: false,
        tintColor: isDarkCtx ? AppColors.darkSurface : Colors.white,
        tintOpacity: isDarkCtx ? 0.86 : 0.92,
        borderColor: isDarkCtx ? AppColors.darkBorderStrong : AppColors.lightBorderStrong,
        chromaticEdge: false,
        interactiveGlare: false,
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomInset),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: (isDarkCtx ? Colors.white : Colors.black).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Flexible(
                child: Material(
                  type: MaterialType.transparency,
                  child: builder(ctx),
                ),
              ),
            ],
          ),
        ),
      );

      return content;
    },
  );
}

/// Thin helper wrapper around [SlidingPillTrack] tuned to the app's AMOLED Dark
/// and crisp Daylight Light tokens.
class AppSlidingPill extends StatelessWidget {
  const AppSlidingPill({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 42.0,
    this.pillColor,
    this.activeTextColor,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final Color? pillColor;
  final Color? activeTextColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SlidingPillTrack(
      labels: labels,
      selectedIndex: selectedIndex,
      onChanged: onChanged,
      height: height,
      trackColor: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.055),
      pillColor: pillColor ?? (isDark ? const Color(0xFF252936) : Colors.white),
      activeTextColor: activeTextColor ?? cs.onSurface,
      inactiveTextColor: cs.onSurfaceVariant,
    );
  }
}

/// Triggers a light selection haptic tap cleanly.
void appHapticTick() => HapticFeedback.selectionClick();
