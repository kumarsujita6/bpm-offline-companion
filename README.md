# BPM Offline Companion

100% offline-first Android companion app (`com.indiapost.bpmhelper`) built with Flutter for India Post **Gramin Dak Sevak Branch Postmasters (GDS BPMs)** operating in remote areas with poor network connectivity.

## Features
- **100% Offline Calculators**: On first launch, `assets/data/rates.json` is stored in `SharedPreferences`; all calculations read exclusively from local storage with zero internet required.
- **Small Savings Calculators**:
  - 5-Yr RD (quarterly compounding, 6-month & 12-month advance deposit rebate, default fee calculator)
  - Sukanya Samriddhi Account (SSA: 15-yr deposit, 21-yr maturity + 21-year breakdown table)
  - Time Deposit (1, 2, 3, 5-Yr annual payout with quarterly compounding)
  - Monthly Income Scheme (MIS) & Senior Citizens Savings Scheme (SCSS)
  - Public Provident Fund (PPF 15-yr) & National Savings Certificate (NSC 5-yr)
  - Kisan Vikas Patra (KVP doubling period) & Savings Account (SB)
- **PLI & RPLI Calculators**:
  - Supports Santosh, Suraksha, Sumangal, Yugal Suraksha (PLI) and Gram Santosh, Gram Suraksha, Gram Sumangal, Gram Priya (RPLI)
  - Official age-wise tabular rates per ₹1,000 SA, High Sum Assured rebate, modal savings, Year 1 vs. Year 2+ GST slabs, total paid, accrued bonus, and maturity value
- **Customer Pitch Mode (English / ଓଡ଼ିଆ)**:
  - High-contrast outdoor-readable Material 3 summary card ("You Pay → You Get")
  - English / Odia toggle & fullscreen customer view
  - 100% offline PDF slip export (with bundled NotoSans & NotoSansOriya fonts) and WhatsApp/text sharing
- **Rate Manager & GitHub Sync**:
  - Edit rates offline when new circulars arrive
  - Sync from a configurable GitHub Raw `rates.json` URL with schema validation
  - Reset to bundled defaults at any time

## Automated APK Releases
Pushing any `v*` tag (e.g., `v1.0.3`) or triggering **Actions → Build and Release Android APK** builds and attaches `BPM-Offline-Companion-<version>.apk` via `.github/workflows/release-apk.yml`.

---

**Developed & Hosted by Sujit Kumar Mishra**  
*BPM, Ghodapalan BO, KabiSuryanagar SO*
