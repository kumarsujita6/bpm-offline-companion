/// Application identity, version, disclaimers, and branding constants.
class AppInfo {
  AppInfo._();

  static const String appName = 'Post Office Companion';
  static const String appVersion = '1.4.1';
  static const String creditLine1 = 'Developed & Hosted by Sujit Kumar Mishra';
  static const String creditLine2 = 'BPM, Ghodapalan BO, KabiSuryanagar SO';
  static const String slipFooter =
      'Prepared via Post Office Companion | Ghodapalan BO, KabiSuryanagar SO';

  static const String disclaimerEn =
      'Independent personal productivity utility; not affiliated with, endorsed by, '
      'or an official app of India Post / Department of Posts. Always verify final '
      'figures against official DARPAN/Finacle/McCamish systems and current DoP circulars.';

  static const String disclaimerOr =
      'ଏହା ଏକ ସ୍ୱାଧୀନ ବ୍ୟକ୍ତିଗତ ସହାୟକ ଆପ୍; ଏହା India Post / ଡାକ ବିଭାଗର ଅଧିକୃତ ଆପ୍ ନୁହେଁ। '
      'ଚୂଡ଼ାନ୍ତ ହିସାବ DARPAN/Finacle/McCamish ଏବଂ ବର୍ତ୍ତମାନର DoP ସର୍କୁଲାର ସହ ଯାଞ୍ଚ କରନ୍ତୁ।';

  static const String slipDisclaimerEn =
      'Unofficial estimate; subject to official DoP terms. Not affiliated with India Post / Department of Posts.';

  static const String slipDisclaimerOr =
      'ଅନଧିକୃତ ଅନୁମାନିତ ହିସାବ; ସରକାରୀ DoP ନିୟମ ଅନୁଯାୟୀ ପରିବର୍ତ୍ତନଶୀଳ। ଏହା India Post / ଡାକ ବିଭାଗର ଅଧିକୃତ ଆପ୍ ନୁହେଁ।';

  /// Builds a normalized slip footer using the user's saved office profile when available.
  static String formatSlipFooter({String? boName, String? soName}) {
    final bo = _cleanOfficeLabel(boName, 'BO');
    final so = _cleanOfficeLabel(soName, 'SO');
    if (bo != null && so != null) {
      return 'Prepared via $appName | $bo, $so';
    }
    if (bo != null) {
      return 'Prepared via $appName | $bo';
    }
    if (so != null) {
      return 'Prepared via $appName | $so';
    }
    return slipFooter;
  }

  static String? _cleanOfficeLabel(String? raw, String suffix) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    final base = trimmed
        .replaceAll(RegExp(r'\s*(?:B\.?O\.?|S\.?O\.?|H\.?O\.?)$', caseSensitive: false), '')
        .trim();
    return base.isEmpty ? null : '$base $suffix';
  }
}
