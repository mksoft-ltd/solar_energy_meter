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
| test | done (8 open bugs, skipped tests) | 2026-12-18 | `flutter analyze` clean; `flutter test` **305 passed, 13 skipped** (81 before this stage). Plan, coverage map and 10-minute outdoor device checklist: `docs/TEST_PLAN.md`. Bugs (each a failing test, `skip:` until fixed): BUG-1 NaN camera exposure poisons sky factor + loses later readings (Medium); BUG-2 parseNum accepts NaN/Infinity; BUG-3 backward clock step freezes session integration (Medium); BUG-4 unit/azimuth rounding boundary; BUG-5 any settings write restarts GPS; BUG-6 dialog TextEditingController disposed during exit animation; BUG-7 meter stat row overflows at 320 pt ×1.35 text; BUG-8 day forecast skips/repeats a date across DST. Screenshot journey `integration_test/screenshots_test.dart` (spec order 01–06) passed on iPhone 17 Pro Max sim iOS 26.0 via `integration_test/capture_ios.sh`: 6 distinct 1320x2868 captures. Android not run. Native sensor bridges are untested by `flutter test`; the device checklist covers them. |
| fix round (stage 3 bugs) | done | 2026-12-18 | BUG-1..8 + 2 observations fixed in `476aa0f`; `flutter analyze` clean; `flutter test` **330 passed, 0 skipped** (also `--run-skipped` and `TZ=Europe/London`); `flutter build apk --debug` OK; no native code touched. Details in `docs/TEST_PLAN.md`. |
| code-review | blocked: FAIL (2 Major) | 2026-12-18 | `docs/audits/code-review.md` at `d073bb4`. **Major-1:** a session recorded while on another tab integrates a frozen attitude/held sky — Riverpod 3 pauses the sensor StreamProviders once `meterProvider` has no listener, events buffer unbounded and replay on return (probe: 294.5 W frozen vs 38.9 W true); fix = app-lifetime `container.listen(meterProvider)` (probe-verified) + `SensorHold` release when route covered. **Major-2:** iOS camera already denied/restricted is returned from `onListen` (`SensorsPlugin.swift:140-141`), which Flutter reports via `FlutterError.reportError`, never the stream → meter stuck "Reading sky…" on assumed clear sky, no banner; fix = send via sink + Dart guard on `caps.cameraPermission`. Minors: Android monotonic clock excludes deep sleep (session duration shrinks after lock), camera 30 fps for 4 Hz use, non-denied brightness errors stuck "waiting". DST at `daily_yield.dart:60` is a non-issue (solar-noon UTC window). Maths, orientation conventions, channel names, persistence order verified OK. Native fixes need `flutter build ios` + device checklist steps 4/9 on a second launch. |
| security | done — PASS | 2026-12-18 | `docs/audits/security.md`. 0 Critical/High/Medium. Verified on built artifacts: merged release manifest has no INTERNET/FINE/BACKGROUND location, geolocator service removed, not debuggable, R8 on; dex has no network/tracking SDKs; SCREENSHOT_MODE seed absent from a release built WITH the define; iOS binary has no `requestAlwaysAuthorization`, purpose strings match linked APIs, camera frames never read. Low: SEC-1 round stored lat/lon to 0.01° + `NSLocationDefaultAccuracyReduced` (iOS can store a precise fix); SEC-2 make Android backup choice explicit. Info: privacy URL 404 until release. Labels: Data Not Collected / no data collected or shared. |
| monetisation | done (PASS) | 2026-12-18 | `docs/audits/monetisation.md`. Keep £2.99 (paid band £1.69–£4.99; closest analogue VisTech SolarMeter £2.99 iOS / £4.99 Play). No IAP/ads/tip deps or price strings; review prompt compliant, `flutter test test/review` 16/16. Must-fix before publish: `AppConstants.appStoreId` placeholder. Play price: UI £2.99 (tax-incl) / API £2.49 tax-excl; suggest explicit US $2.99, €2.99. iOS Family Sharing automatic. |
| metadata | pending | | Copy must not claim measurement-grade accuracy. |
| compliance | pending | | |
| publish | pending | | Android keystore not yet generated (gradle wired to house pattern). iOS uses CocoaPods (SPM disabled in pubspec). |
| website | pending | | |
