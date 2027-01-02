class AppConstants {
  AppConstants._();

  static const appName = 'MyBudget';
  static const defaultCurrencyCode = 'BDT';

  /// Keep both in step with `version:` in pubspec.yaml. A test checks them.
  static const version = '1.3.2';
  static const buildNumber = 6;

  /// Public pages (GitHub Pages, `gh-pages` branch).
  static const _site = 'https://babulakter07.github.io/MyBudget';
  static const privacyUrl = '$_site/privacy-policy.html';
  static String manualUrl(String languageCode) =>
      '$_site/manual/MyBudget-manual-${languageCode == 'bn' ? 'bn' : 'en'}.html';
}
