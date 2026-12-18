/// App-wide constants. Store identifiers live here so release tooling can
/// find them in one place.
abstract final class AppConstants {
  static const String appName = 'Solar Energy Meter';
  static const String bundleId = 'com.froggyeye.solarenergymeter';

  /// App Store Connect numeric app id, used by "Rate the app" on iOS.
  /// Pinned by test/core/app_constants_test.dart (all digits, this record).
  static const String appStoreId = '6848908797';
  static bool get appStoreIdIsPlaceholder => int.tryParse(appStoreId) == null;

  static const String privacyPolicyUrl =
      'https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html';
  static const String supportUrl = 'https://solarenergymeter.froggyeye.com';
  static const String contactEmail = 'info@froggyeye.com';
  static const String copyright = '© 2026 Froggy Eye Ltd';
}
