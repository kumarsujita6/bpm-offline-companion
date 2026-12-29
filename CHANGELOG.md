# Changelog

All notable changes to **Post Office Companion** are documented in this file.

## [1.6.1] - 2026-12-30

### Fixed
- **Removed Muddy Frosted-Glass Glare**: Replaced `LiquidGlassSurface` and `SpotlightCard` glare across standard cards, sheets, dialogs, sticky footers, and the Home dashboard with crisp solid elevated surfaces (**AMOLED Dark**: `#000000` canvas, `#111318` cards, `#191C24` inner surfaces, `1px` `Color(0x1AFFFFFF)` border; **Light**: `#F3F5F8` canvas, pure `#FFFFFF` cards, `1px` `Color(0x140F172A)` border + soft shadow). Kept `flutter_motion_kit` focused on `MotionNumberFlow`, `SpringPress`, `MorphIcon`, `SlidingPillTrack`, and one-shot `BorderBeam` strictly on Hero Result / Customer Summary cards.
- **High-Contrast Pills, Chips, Inputs & DOB Picker**: Tuned `SlidingPillTrack` tracks (`#191C24` / `#E6E9EF`), active pills (`#C8322B` primary / `#2A2F3D` neutral dark / `#FFFFFF` light), and inactive labels (`#A1A8B8` / `#475569`); added reusable `AppChipPill` (`#191C24` / `#2A303E` / `#CBD5E1` unselected, `#2B1416` / `#E04842` / `#FEE2E2` selected in dark); sharpened `InputDecorationTheme` borders, floating labels, and calendar icons; gave the DOB wheel bottom sheet a solid `#14171F` / `#FFFFFF` surface with `CupertinoTheme` brightness matching and high-contrast `#FBBF24` / `#B91C1C` ANB subtitle.
- **Customer Summary Hero Polish**: Rich `#14161D` dark surface (`<8%` subtle corner glow, zero white fog) with pure `#FFFFFF` `Total Invested` and warm gold `#FBBF24` `Maturity` figures.
- **Opaque Horizontal Slide Transitions**: Replaced translucent fade overlap in `AppTheme` and `AppPageRoute` with a crisp `240ms` opaque horizontal slide transition (`MotionCurves.easeOutExpo` / `snappyOut`) so screens never bleed through during navigation.
- **Non-Truncating Headers & Cleaner Home Card**: Kept full `Post Office Companion` title untruncated on `360dp` phones with a dedicated full-width office subtitle line and compact `38dp` theme/settings buttons; shortened `Small Savings Calculators` AppBar title to `Small Savings`; replaced the redundant 9-scheme subtitle on the Home card with `"Instant maturity & interest calculators"`.

## [1.6.0] - 2026-12-29

### Added
- **Centralized Design System (`lib/theme/app_theme.dart`)**: Dual-theme architecture featuring pitch-black **AMOLED Dark Mode** (`#000000` canvas, `#0D0E12` / `#14161C` elevated surfaces, subtle low-opacity white specular borders, Postal Crimson + warm Amber/Gold accents) as the default hero look alongside a high-legibility **Daylight Light Mode** (`#F5F6F8`).
- **Reusable Motion Primitives (`lib/widgets/motion_ui/motion_ui.dart`)**: Integrated `flutter_motion_kit` (`v0.2.0`) via `AppAmbientBackdrop`, `AppGlassCard`, `AppHeroMetricCard`, `AppCurrencyFlow`, `AppSpotlightTile`, `AppActionButton`, `AppIconButton`, `AppSlidingPill`, `AppPageRoute`, and `showAppGlassSheet`.
- **Queue Reordering in Batch Barcode Relay**: Added `SortableList<BarcodeRelayItem>` inside a frosted bottom sheet to drag-and-reorder queued articles before launching Office Scan Relay.
- **Motion UI Smoke Tests (`test/motion_ui_test.dart`)**: Automated dark & light theme verification for `BackdropGroup` blur batching, zero overflows/exceptions, camera preview glass exclusion, and pure flat `#FFFFFF`/`#000000` barcode rendering.

### Changed
- **Home Dashboard & Onboarding**: Frosted hero banner with active interest-rate quarter pill, office identity subtitle, `MorphIcon` theme toggle, staggered `MotionEnter` entrances, `SpotlightCard` + `SpringPress` bento grid, and `BackdropGroup`-batched glass cards.
- **Financial Calculators & Comparisons (Small Savings, PLI/RPLI, Plan Finder)**: `SlidingPillTrack` selectors, rolling per-digit `MotionNumberFlow` currency outputs with `FontFeature.tabularFigures()`, one-shot `BorderBeam` hero calculation cards, `MorphIcon` breakdown chevrons, and tactile `SpringPress` presets/actions.
- **TD Commission Bill, Rate Manager & Modals**: Frosted `BackdropGroup`-batched cards, rolling commission total footer with one-shot `BorderBeam`, `MorphIcon` lock/edit/export controls, and glass bottom sheets/dialogs (including in-app update dialog and rate diff preview) without altering PDF generation or signature blocks.
- **Barcode Relay & Display Guardrails**: Added `MorphIcon` camera controls (Pause/Resume, Front/Rear, Torch), compact `MotionNumberFlow` scanned-count pill, and one-shot `BorderBeam` on the last-scanned card while strictly keeping live camera preview free of `LiquidGlassSurface`/`BackdropFilter` and keeping Office Scan Relay barcodes flat pure `#000000` on `#FFFFFF`.
- **100% Offline & Reduced Motion**: Zero network font/CDN fetches; all custom transitions honor `MediaQuery.disableAnimationsOf(context)` with no continuous idle loops.

## [1.5.1] - 2026-12-29

### Fixed
- Restored full India Post 1D/2D barcode scanning formats (`code128`, `code39`, `code93`, `itf14`, `codabar`, `ean13`, `ean8`, `upcA`, `upcE`, `qrCode`, `dataMatrix`) and responsive `250ms` detection timeout.
- Added Code 39 `*...*` asterisk & control-character normalization, mail bag label classification, widened domestic payload support, per-code duplicate cooldown before haptic/tone alerts, invalid-code feedback, tap-to-focus, zoom slider, and Code 39 display option.
