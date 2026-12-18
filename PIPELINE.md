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
| design | done | 2026-12-18 | Brand "Daylight Instrument" (`store_assets/BRAND.md`): Meter Ink `#17140F` + Sun Gold `#FFB21E`, no blue (distinct from SolarWise). OpenArt **160 credits** (24000 → 23840; 2 × nano-banana-pro icon, 2 × gpt-image-2 bg); chosen icon `store_assets/icon/openart/FpjlTHlg8H7iLxunhDXz.png` (gauge arc + sun disc), finished by `store_assets/icon/build_icon.py` (run with `/opt/homebrew/bin/python3.14`) → 1024 RGB master, adaptive fg/monochrome, proofs 180/120/48 + round mask; wired with flutter_launcher_icons (pbxproj bug reverted). Feature graphic `store_assets/feature_graphic/feature_graphic_1024x500.png`. Theme: AA-contrast palette for sunlight (light primary was 2.9:1), tabular figures. Gates: analyze clean, 96 tests green, `flutter build apk --debug` OK. Screenshot set: `store_assets/screenshot_specs.md` (6 shots, dark, full-screen captures). |
| test | pending | | |
| code-review | pending | | |
| security | pending | | |
| monetisation | pending | | Paid upfront, no IAP; review prompt implemented (see spec). |
| metadata | pending | | Copy must not claim measurement-grade accuracy. |
| compliance | pending | | |
| publish | pending | | Android keystore not yet generated (gradle wired to house pattern). iOS uses CocoaPods (SPM disabled in pubspec). |
| website | pending | | |
