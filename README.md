# Post Office Companion

[![Download Latest APK](https://img.shields.io/badge/Download-Latest%20APK-C62828?style=for-the-badge&logo=android)](https://github.com/kumarsujita6/bpm-offline-companion/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=for-the-badge)](LICENSE)

100% offline-first Android companion app (`com.indiapost.bpmhelper`) built with Flutter for **Gramin Dak Sevak Branch Postmasters (GDS BPMs)** working in remote areas with poor network connectivity.

> **Disclaimer:** Independent personal productivity utility; not affiliated with, endorsed by, or an official app of India Post / Department of Posts. Always verify final figures against official DARPAN/Finacle/McCamish systems and current DoP circulars.

## Download & Updating (Minimum Android 7.0 / API 24)
- Download the latest signed release from **[GitHub Releases](https://github.com/kumarsujita6/bpm-offline-companion/releases/latest)** (`arm64` for modern 64-bit phones, `32bit` for older devices; `.sha256` checksums are attached alongside each APK).
- **Updating without losing saved drafts:**
  1. Do **not** uninstall your existing app first.
  2. Download the new APK (or use **Settings → Check for Updates**, which verifies SHA-256 automatically) and install directly over the old version.
  3. All BO/SO/HO profiles, TD Commission Bill drafts, saved quotes, and local rate settings migrate automatically.

## Features
- **Small Savings Calculators (100% Offline):** 5-Yr RD (quarterly compounding, 6–60 mo advance deposit rebate, default fee stepper & revival alert), SSA (15-yr deposit / 21-yr maturity + yearly table), TD (1/2/3/5-Yr), MIS (Single/Joint), SCSS, PPF, NSC, KVP (dynamic doubling months), SB, plus offline Quick-Reference Cheat Sheet.
- **Smart Plan Finder & Lump Sum Comparison:** Budget-matched RPLI/PLI options rounded **down strictly within budget** in ₹10,000 SA multiples (Monthly, Quarterly, Half-Yearly, Yearly), modal pre-GST & Yr 1/Yr 2+ GST breakdown, guaranteed vs. illustrative bonus badges, Senior Citizen (60+) SCSS toggle, and EN/ଓଡ଼ିଆ WhatsApp share.
- **PLI & RPLI Calculators:** Santosh, Suraksha, Sumangal, Yugal Suraksha (PLI) and Gram Santosh, Gram Suraksha, Gram Sumangal, Gram Priya (RPLI) with Age/DOB (ANB) picker, High SA rebate, Year 1 vs. Year 2+ GST slabs, Sum Assured + Accrued + Terminal Bonus reconciliation, and explicit modal rebate fallback notice where only Monthly PDFs exist.
- **Customer Pitch Mode (English / ଓଡ଼ିଆ) + Crisp Odia Slips:** High-contrast outdoor-readable summary card, fullscreen customer view with privacy reset, and HarfBuzz-shaped `RepaintBoundary` PNG export (**Share Image for WhatsApp**) + PNG-in-PDF print (**no broken Odia conjuncts**).
- **TD Commission Bill:** Persistent BO/SO/HO profile, New Month rollover, duplicate account warnings (current & previous month), tenure-wise subtotal strip, Undo delete, Rupees-in-words, and atomic non-splitting A4 PDF pagination (BPM acceptance → SPM approval → BPM receipt + BO Date Stamp).
- **Barcode Relay:** Batch Code 128/QR capture with haptic + distinct audio tones, front/rear camera preference, torch toggle, duplicate counter, max-brightness wakelock display with volume-button stepping, and CSV / printable Manifest PDF export.
- **Offline Rate Sync & Peer-to-Peer Share:** Schema v2 canonical `assets/data/rates.json` with HTTPS-only GitHub Raw sync, stale-date rejection, backup-before-replace, **"What Changed" diff preview**, manual read-only lock toggle, P2P `rates.json` Export/Import, and **1-tap Local JSON Backup & Restore**.
- **In-App Updater (SHA-256 Verified):** User-initiated HTTPS checks against GitHub Releases showing version, changelog, and APK size before downloading; verifies `.sha256` sidecar checksum before invoking Android's installer.
- **Zero Accounts, Zero Telemetry, Zero Real PII:** No login walls, no cloud backend, no analytics SDKs, and no customer Aadhaar/PAN/phone storage.

## Local Build & Verification
```bash
python scripts/validate_rates.py --check-drift
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

## Automated Releases & CI
- `.github/workflows/ci.yml` validates `rates.json` schema/drift, `flutter analyze`, and `flutter test` on every push/PR to `main`.
- `.github/workflows/release-apk.yml` verifies tag-vs-`pubspec.yaml` version match, runs validator/analyze/tests, builds signed split APKs (`arm64-v8a` & `armeabi-v7a`) with `.sha256` sidecars, and publishes a public GitHub Release.
- `.github/workflows/quarterly-rate-check.yml` checks India Post small savings rates every quarter and opens a review PR when changes are detected.

## Screenshots Note
When adding screenshots to this repository or README, use **strictly sanitized synthetic mock data** (never real customer names, account numbers, PR numbers, or personal phone numbers).

## License
Released under the [MIT License](LICENSE).

---

**Developed & Hosted by Sujit Kumar Mishra**  
*BPM, Ghodapalan BO, KabiSuryanagar SO*
