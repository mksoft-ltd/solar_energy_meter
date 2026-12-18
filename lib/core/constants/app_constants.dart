/// App-wide constants. Store identifiers live here so release tooling can
/// find them in one place.
abstract final class AppConstants {
  static const String appName = 'Solar Energy Meter';
  static const String bundleId = 'com.froggyeye.solarenergymeter';

  /// App Store Connect numeric app id, used by "Rate the app" on iOS.
  ///
  /// PLACEHOLDER: the conductor fills this in from App Store Connect before
  /// release. `appStoreIdIsPlaceholder` stays true until then, and the
  /// release checklist (docs/PRODUCT_SPEC.md) refuses to ship with it.
  static const String appStoreId = 'ASC_APP_ID_PLACEHOLDER';
  static bool get appStoreIdIsPlaceholder => int.tryParse(appStoreId) == null;

  static const String privacyPolicyUrl =
      'https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html';
  static const String supportUrl = 'https://solarenergymeter.froggyeye.com';
  static const String contactEmail = 'info@froggyeye.com';
  static const String copyright = '© 2026 Froggy Eye Ltd';
}
