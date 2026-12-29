import 'package:flutter/services.dart';
import 'package:flutter_motion_kit/flutter_motion_kit.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

export 'package:flutter_motion_kit/flutter_motion_kit.dart';

/// Clean solid scaffold wrapper matching pitch-black AMOLED Dark or crisp Light
/// canvas — no foggy glow wash behind cards.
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
    return ColoredBox(
      color: isDark ? AppColors.darkScaffold : AppColors.lightScaffold,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

/// Crisp solid elevated card replacing muddy frosted glass glare.
///
/// - **Dark Mode:** `#111318` fill + crisp `1px` `Color(0x1AFFFFFF)` border.
/// - **Light Mode:** `#FFFFFF` fill + `1px` `Color(0x140F172A)` border + subtle soft shadow.
///
/// Legacy glass parameters remain accepted for compatibility but never introduce
/// milky specular overlays or blur fog.
class AppGlassCard extends StatelessWidget {
  const AppGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = AppRadii.cardBorder,
    this.blurSigma = 0.0,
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
    final bg = tintColor ?? (isDark ? AppColors.darkSurfaceCard : AppColors.lightSurface);
    final border = borderColor ?? (isDark ? AppColors.darkBorder : AppColors.lightBorder);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: borderRadius,
        border: Border.all(color: border, width: borderWidth),
        boxShadow: shadows ?? (isDark ? null : AppColors.lightCardShadow),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Hero output card combining a subtle one-shot [BorderBeam] hairline, a clean
/// rich solid surface (`#14161D` dark / `#FFFFFF` light with `<7%` corner glow),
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
    final bg = isDark ? AppColors.darkHeroCard : AppColors.lightSurface;

    return BorderBeam(
      borderRadius: AppRadii.heroBorder,
      beamColor: beam,
      strokeWidth: 1.25,
      loop: false,
      triggerKey: triggerKey ?? formattedValue,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          gradient: RadialGradient(
            center: const Alignment(-0.85, -0.9),
            radius: 1.3,
            colors: [
              accent.withValues(alpha: isDark ? 0.07 : 0.045),
              bg,
            ],
          ),
          borderRadius: AppRadii.heroBorder,
          border: Border.all(
            color: accent.withValues(alpha: isDark ? 0.32 : 0.24),
            width: 1,
          ),
          boxShadow: isDark ? null : AppColors.lightCardShadow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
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
                  color: isDark ? AppColors.goldDark : cs.onSurface,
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

/// Interactive tactile tile wrapping a crisp solid [AppGlassCard] in [SpringPress]
/// — zero foggy spotlight or glass glare.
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
    final card = AppGlassCard(
      padding: padding,
      borderRadius: borderRadius,
      grouped: grouped,
      tintColor: tintColor,
      borderColor: borderColor,
      child: child,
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

/// High-contrast selectable chip pill wrapped in [SpringPress].
///
/// - **Unselected Dark:** `#191C24` fill, `#2A303E` border, `#CBD5E1` text.
/// - **Selected Dark:** `#2B1416` fill, `#E04842` border, `#FEE2E2` bold text.
/// - **Unselected Light:** `#F1F3F6` fill, `#D5DBE5` border, `#334155` text.
/// - **Selected Light:** `#FDECEC` fill, `#E04842` border, `#B91C1C` bold text.
class AppChipPill extends StatelessWidget {
  const AppChipPill({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    this.expandFit = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;
  final bool expandFit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color bg;
    final Color border;
    final Color fg;
    if (selected) {
      bg = isDark ? AppColors.darkChipSelectedBg : AppColors.lightChipSelectedBg;
      border = isDark ? AppColors.darkChipSelectedBorder : AppColors.lightChipSelectedBorder;
      fg = isDark ? AppColors.darkChipSelectedText : AppColors.lightChipSelectedText;
    } else {
      bg = isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;
      border = isDark ? AppColors.darkChipBorder : AppColors.lightChipBorder;
      fg = isDark ? AppColors.darkChipText : AppColors.lightChipText;
    }

    final textWidget = Text(
      label,
      maxLines: 1,
      style: AppTypography.tabular(
        theme.textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    );

    return SpringPress(
      onTap: onTap,
      pressedScale: 0.92,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: MotionCurves.easeOutExpo,
        alignment: expandFit ? Alignment.center : null,
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: border, width: selected ? 1.25 : 1.0),
        ),
        child: expandFit ? FittedBox(fit: BoxFit.scaleDown, child: textWidget) : textWidget,
      ),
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
      bg = backgroundColor ?? (isDark ? AppColors.crimsonPill : cs.primary);
      fg = foregroundColor ?? Colors.white;
      border = borderColor != null ? Border.all(color: borderColor!, width: 1) : null;
    } else {
      bg = backgroundColor ??
          (isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated);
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

/// Tactile circular solid icon button wrapping [SpringPress] and optional
/// [MorphIcon] state swaps.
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
    this.size = 40.0,
    this.iconSize = 19.0,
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
        (isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurface);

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
                    right: 0,
                    top: 0,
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

/// Crisp **opaque** horizontal slide transition (240ms, `MotionCurves.easeOutExpo`).
/// Zero translucent ghosting or bleed-through between incoming and outgoing screens.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  AppPageRoute({
    required WidgetBuilder builder,
    super.settings,
  }) : super(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 240),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              buildOpaqueSlideTransition(
            context: context,
            animation: animation,
            secondaryAnimation: secondaryAnimation,
            child: child,
          ),
        );
}

/// Displays a crisp solid elevated modal bottom sheet (`#14171F` dark / `#FFFFFF` light)
/// with smooth spring-like timing and a clean handle bar.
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
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.72 : 0.42),
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 190),
      curve: MotionCurves.easeOutExpo,
      reverseCurve: MotionCurves.snappyOut,
    ),
    builder: (ctx) {
      final isDarkCtx = Theme.of(ctx).brightness == Brightness.dark;
      final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

      return DecoratedBox(
        decoration: BoxDecoration(
          color: isDarkCtx ? AppColors.darkSurface : AppColors.lightSurface,
          borderRadius: AppRadii.sheetBorder,
          border: Border.all(
            color: isDarkCtx ? AppColors.darkBorderStrong : AppColors.lightBorder,
            width: 1,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomInset),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: (isDarkCtx ? Colors.white : const Color(0xFF0F172A))
                          .withValues(alpha: isDarkCtx ? 0.24 : 0.18),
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
        ),
      );
    },
  );
}

/// High-contrast wrapper around [SlidingPillTrack].
///
/// - **Dark Mode:** Track `#191C24`, active pill `#C8322B` (`isPrimary: true`) or `#2A2F3D`,
///   pure `#FFFFFF` active text, `#A1A8B8` inactive text.
/// - **Light Mode:** Track `#E6E9EF`, active pill `#C8322B` (`isPrimary: true`) or `#FFFFFF`,
///   high-contrast active text, `#475569` inactive text.
class AppSlidingPill extends StatelessWidget {
  const AppSlidingPill({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 42.0,
    this.pillColor,
    this.activeTextColor,
    this.isPrimary = false,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final Color? pillColor;
  final Color? activeTextColor;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedPill = pillColor ??
        (isPrimary
            ? AppColors.crimsonPill
            : (isDark ? AppColors.darkSurfaceHigh : Colors.white));
    final resolvedActiveText = activeTextColor ??
        (isPrimary
            ? Colors.white
            : (isDark ? Colors.white : AppColors.lightText));

    return SlidingPillTrack(
      labels: labels,
      selectedIndex: selectedIndex,
      onChanged: onChanged,
      height: height,
      trackColor: isDark ? AppColors.darkSurfaceElevated : AppColors.lightTrack,
      pillColor: resolvedPill,
      activeTextColor: resolvedActiveText,
      inactiveTextColor: isDark
          ? AppColors.darkPillInactiveText
          : AppColors.lightPillInactiveText,
    );
  }
}

/// Triggers a light selection haptic tap cleanly.
void appHapticTick() => HapticFeedback.selectionClick();
