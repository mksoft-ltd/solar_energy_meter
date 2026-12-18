# Solar Energy Meter — pipeline tracker

Conductor: ship-app skill. House facts: `~/.claude/house-facts.md`.

## Founder decisions (fixed before build)
- Name: **Solar Energy Meter** · package/bundle ID `com.froggyeye.solarenergymeter` (both platforms) · website `https://solarenergymeter.froggyeye.com`
- Monetisation: **paid upfront £2.99**. No IAP, no ads, no paywall; every feature for every user.
- **iPhone only** (TARGETED_DEVICE_FAMILY = 1), portrait, iOS 15.0+.
- Local-first: no accounts, backend, analytics or crash SDKs; core function needs no network.
- Measurement approach: hybrid model + sensor (solar position + clear-sky model, phone attitude, sky factor from light sensor / camera exposure). All readings presented as estimates.
- Privacy policy URL: `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html`

## Store records (created before build)
- iOS bundle ID registered: ASC bundleId resource `5W25N62KX6` (team 696939LPWV)
- App Store Connect numeric app id: **not yet known** — `AppConstants.appStoreId` is a placeholder (`ASC_APP_ID_PLACEHOLDER`) until the conductor supplies it.
- Play Console app: **4973277611096602321**

## Stages

| Stage | Status | Date | Notes |
|---|---|---|---|
| build | done | 2026-12-18 | flutter analyze clean; 81 tests green; `flutter build apk --debug` + `--release` and `flutter build ios --no-codesign` OK; applicationId / CFBundleIdentifier verified `com.froggyeye.solarenergymeter`; iOS 27 simulator launch OK (no UIScene crash). Spec: `docs/PRODUCT_SPEC.md`. Open: appStoreId placeholder, default launcher icons. |
| design | pending | | Theme tokens centralised in `lib/core/theme/app_theme.dart`. Screenshot mode: `--dart-define=SCREENSHOT_MODE=true`. |
| test | pending | | |
| code-review | pending | | |
| security | pending | | |
| monetisation | pending | | Paid upfront, no IAP; review prompt implemented (see spec). |
| metadata | pending | | Copy must not claim measurement-grade accuracy. |
| compliance | pending | | |
| publish | pending | | Android keystore not yet generated (gradle wired to house pattern). iOS uses CocoaPods (SPM disabled in pubspec). |
| website | pending | | |
