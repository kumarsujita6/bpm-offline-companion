# Changelog

All notable changes to **Post Office Companion** are documented in this file.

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
