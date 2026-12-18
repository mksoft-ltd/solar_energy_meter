# Solar Energy Meter: store compliance audit (stage 6)

Auditor: app-store-review-auditor, 2026-12-18. Commit audited: `b039e7b` (fix rounds 1–3 + stage-5 metadata).
Scope: Apple App Store (iPhone only) and Google Play (phones). Paid upfront £2.99, no IAP, no ads, no accounts, no backend.

## Artifacts examined (built and opened, not taken from earlier notes)

| Artifact | How it was checked | Result |
|---|---|---|
| iOS release binary | `flutter build ios --no-codesign` on `b039e7b` (exit 0, 18.7 MB) | Built |
| Built `Runner.app/Info.plist` | `plutil -p` | `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSLocationDefaultAccuracyReduced = true`, `ITSAppUsesNonExemptEncryption = false`, `UIDeviceFamily = [1]`, `MinimumOSVersion 15.0`, portrait only, built with the iOS 27.2 SDK / Xcode 27 |
| Runner symbols | `nm -u`, `otool -L` | Links AVFoundation, CoreLocation, CoreMotion, CoreMedia. Classes: `AVCaptureSession`, `AVCaptureDeviceInput`, `AVCaptureVideoDataOutput`, `CLLocationManager`, `CMMotionManager`. **No** `AVCaptureVideoPreviewLayer`, `AVCapturePhotoOutput`, `AVCaptureMovieFileOutput`, `PHPhotoLibrary`, `NSURLSession`, `ASIdentifierManager`/ATT, `CMPedometer`/`CMMotionActivity`, microphone or contacts |
| Plugin frameworks | `strings` | `geolocator_apple` contains only `requestWhenInUseAuthorization` (the `BYPASS_PERMISSION_LOCATION_ALWAYS` Podfile macro works). Privacy manifests present for Flutter, geolocator_apple, in_app_review, connectivity_plus, url_launcher_ios, shared_preferences_foundation. `integration_test.framework` is also embedded (see L-1) |
| `App.framework` (Dart AOT) | `strings` | Screenshot seed data absent from release. **The text "The light sensor (Android) or the camera's automatic exposure (iPhone)…" is present** (see B-1) |
| Android release APK | `flutter build apk --release`, `aapt2 dump permissions/badging/xmltree` | Permissions exactly `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE`, and the AndroidX signature permission `…DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. No `INTERNET`, `FINE`/`BACKGROUND_LOCATION`, `CAMERA`, `AD_ID`, or foreground service. targetSdk 36, `allowBackup=true`, no `IntegrationTest` classes in dex. Implied `uses-feature android.hardware.location` (see L-2) |
| Store text | Every file under `ios/fastlane/metadata/**` and `android/fastlane/metadata/**`, read end to end as prose and grepped | Character limits are all within bounds. No leaked AI-chat lines, markdown, price, "free", "#1", "accurate", "precise", "calibrated" or "professional" (as claims). iOS copy has no Android/Google mention; Play copy has no iPhone/camera/Apple mention |
| Store art | `store_assets/icon/app_icon_1024.png`, `store_assets/feature_graphic/feature_graphic_1024x500.png` opened as images | A gauge arc and sun disc on ink. No tick, badge, seal, star, laurel or ribbon (§29). The feature graphic text is the name plus "Estimate the solar output at any spot and angle", which is not a performance or ranking claim |
| Screenshot harness | `lib/core/screenshot/screenshot_mode.dart`, `integration_test/screenshots_test.dart` (no captures exist on disk to open) | The iOS set would show "Light sensor live" (see H-1) |
| URLs | `curl` | Privacy URL **404** (repo `mksoft-ltd/solar_energy_meter` does not exist). `solarenergymeter.froggyeye.com` **does not resolve** (000). `froggyeye.com` 200 `text/html` |

## Findings: Apple App Store

| ID | Severity | Where | Guideline | Finding | Fix |
|---|---|---|---|---|---|
| **B-1** | **Blocker** (must land before the iOS binary is built for upload) | `lib/features/settings/presentation/how_it_works_screen.dart:29` | **2.3.10** (no names of other mobile platforms in the app or metadata); 2.3.3 (screenshots) | The iOS build shows the user, and the reviewer, the sentence "The light sensor **(Android)** or the camera's automatic exposure (iPhone) measures how bright it is". I confirmed this string in the iOS release `App.framework`. The screen is reached from the Meter's info button. The review notes send the reviewer there ("opens 'How the estimate works'"). It is also **screenshot 6** ("How the estimate works, scrolled to top"), and on a 6.9" viewport section 4 sits inside the top screenful. The onboarding already branches on platform (`onboarding_screen.dart:65`); this screen was missed. | Make section 4 platform-specific, the same way as onboarding. On iOS: "The camera's automatic exposure measures how bright it is…". On Android: "The phone's light sensor measures how bright it is…". The same change removes "(iPhone)/camera" from the Play build (P-L1). Add a widget test that pins it: on iOS the screen contains no "Android", and on Android it contains no "iPhone" or "camera". Rebuild iOS and re-run `strings App.framework/App \| grep -c Android` → 0 user-visible hits. |
| **H-1** | **High** (must land before stage 7 captures screenshots) | `lib/core/screenshot/screenshot_mode.dart:230-234` (`_FakeSensors.capabilities`: `lightSensor: true, camera: false`), `:272-299` (samples are `BrightnessSensorKind.lightSensor`), `:173/183/193` (seeded readings' `skyLabel: 'Light sensor live'`); `integration_test/screenshots_test.dart:188` asserts `find.text('Light sensor live')` | **2.3.3 / 2.3.1** (screenshots must show the app as it runs on the device); house lesson: platform-specific text leaking into the other store's captures | The fakes are Android-shaped on both platforms. So the **first iOS screenshot** (the Meter, scrolled to the top, where the status chips render) shows a "Light sensor live" chip, and `meter_screen.dart:218` would print it. A real iPhone never shows this, because it has no light-sensor path and its chip reads "Camera live". The release checklist only guards the reverse case (Play OCR for "camera"). | Make the fakes platform-aware. On iOS: `camera: true, lightSensor: false, cameraPermission: 'granted'`, with samples of kind `cameraBack` at the same lux, so the sky factor stays 94%. Seed reading labels "Camera live" on iOS. Change test line 188 to expect "Camera live" on iOS and "Light sensor live" on Android. Then open every captured PNG: iOS shows "Camera live", with no "Android" and no "Light sensor"; Play shows "Light sensor live", with no "Camera" and no "iPhone". |
| A-M1 | Medium (prerequisite, not a code defect) | `ios/fastlane/metadata/review_information/notes.txt` ("WHY THE CAMERA IS USED…", "IF PERMISSIONS ARE DENIED") | 2.1 (App completeness), 2.3.1 | The notes match the code, but they describe camera behaviour that has never run on hardware: the first-run prompt, the green indicator stopping when the user leaves the Meter or backgrounds the app, the "Camera access is off" banner, and front/rear switching. The simulator has no camera. A crash in `CameraBrightnessStream.start` on a real device would be a 2.1 rejection on the reviewer's first screen. | Covered by prerequisite **P-3**. If any device step differs from the notes, edit the notes before Submit. Do not submit on simulator evidence. |
| A-L1 | Low | Notes / ASC | 4.3(a) | Same-developer neighbour: SolarWise. Assessment below: low risk. | Optional: none required. If a 4.3(a) rejection still arrives, reply with the comparison table below (house-facts §31 recovery path). |
| L-1 | Low | Built `Runner.app/Frameworks/integration_test.framework`; `ios/Runner/GeneratedPluginRegistrant.m:51` | 2.2 / hygiene | `integration_test` is a dev dependency, but it is embedded and registered in the iOS **release** app; Android correctly strips it. It links only UIKit, Foundation and Flutter, has no XCTest link, and no required-reason API strings, so it is not an upload or review blocker. | Optional: exclude it from Release (for example, a `post_install` hook that drops the pod from the Release config, or an `--exclude-dev-dependencies`-style Flutter setting when available). Not required for 1.0.0. |
| L-2 | Low | iPhone-only app on iPad | 2.4.1 | `UIDeviceFamily [1]` is correct. Apple may still review on an iPad in compatibility mode. The front/rear camera and CoreMotion exist there, and the layout is the iPhone layout. | If an iPad is to hand during P-3, open the Meter once on it. Nothing to change. |
| A-I1 | Info | `PrivacyInfo.xcprivacy` | Required-reason API (ITMS-91053) | The Runner has no manifest. Its only time API is `CACurrentMediaTime`, which is not on Apple's required-reason list (that list has `systemUptime` and `mach_absolute_time`). It calls no UserDefaults, file-timestamp or disk-space APIs. Flutter.framework, which uses `systemUptime`, ships its own manifest, as do all five plugins. **Not required.** | Optional belt-and-braces: add a minimal Runner manifest (`NSPrivacyTracking` false, empty collected types, empty accessed APIs). |
| A-I2 | Info | `how_it_works_screen.dart:13` "accurate to about a hundredth of a degree" | 2.3.1 | This describes the NOAA sun-position algorithm (unit-tested to 0.003° against NREL SPA), not a measurement. It is true, and the same screen states the measurement limits. | Keep. |

### Apple items checked and passing
- **Camera with no preview (5.1.1, 2.5.14-style):** only the exposure settings are read. The binary has no preview layer and no photo or movie output, and the frames delegate never touches the pixel buffer (`SensorsPlugin.swift:205-229`). The purpose string is specific: it names what is read, why, and that nothing is taken, shown, saved or sent. iOS shows its green indicator, and the in-app chip reads "Camera live" while the camera runs. The onboarding page 3 discloses the camera before it is used. The review notes explain why there is no preview.
- **Behaviour on denial:** camera denied or restricted → "Camera access is off" banner and the manual sky condition, and everything else works (`sensor_providers.dart:117`, `meter_screen.dart:132-142`). Location denied → banner and Settings > Location > "Enter a location" (`settings_screen.dart:87`). Neither denial blocks an unrelated feature.
- **Location:** when-in-use only (no Always API in the binary), `NSLocationDefaultAccuracyReduced = true`, `LocationAccuracy.low`. The pre-prompt screen's only button is "Continue", and it always leads to the system dialog (`onboarding_screen.dart:107-121`), so there is no 5.1.1(iv) skip-before-prompt pattern. A manual location alternative exists.
- **Accuracy claims (2.3.1):** every surface says "estimate", "≈" or "about". Store text is checked line by line. The descriptions carry the "A phone is not a pyranometer…" limits paragraph. The in-app `EstimateNote` and the "Limits" section repeat it. Screenshot headlines make no accuracy claim. **"Find the best angle" (headline 2)** names a real computed output ("Best fixed angle for this day", `day_forecast_screen.dart:213`, grid-search optimum). It is not a superlative about the app. Acceptable on both stores; no change required.
- **Metadata limits:** name 18/30, subtitle 29/30, keywords 95 and 90 /100, promo 151/170, description 3,499 and 3,492 /4000. No price, no "free", no Android. Kids vocabulary (§31): none. Keywords contain no trademarks.
- **In-app review (1.1.7 / 5.6.1):** only the native `in_app_review` `requestReview()`. No pre-prompt and no rating gate. It is triggered only after a saved session, and Settings "Rate the app" opens the store listing with the real id `6848908797`.
- **Privacy label "Data Not Collected":** this matches the binary (no networking code, no SDKs, plugin manifests declare nothing collected). Tracking: No.
- **Age rating 4+:** `age_rating.json` answers are all None or false. This matches the content: no UGC, no web view, links open externally.
- **Export compliance:** `ITSAppUsesNonExemptEncryption = false` is in the built plist, and that is correct (the app has no cryptography of its own and no networking).
- **Minimum functionality (4.2):** a native sensor-fusion meter (CoreMotion attitude, AVFoundation exposure), a solar model, sessions, profiles and a day view. Not a web wrapper. For a reviewer indoors or at night, the notes give a working path: turn the camera off → "Clear sun" by default → add a 400 W panel at 35°/180° → choose "Saved panel". At night the Meter says the sun is down and Day forecast shows the curve. I checked every UI label the notes cite against the code: "Measure with the camera", "Sky condition (when not measured)", "Add panel", "Rated power per panel", "Panels", "Tilt", "Facing", "Panel angle", "Saved panel", "Day forecast", "Save reading", "Start session", "Measure with the phone", "Rate the app", "Help and support", "Privacy policy". All exist.
- **Paid app specifics:** no IAP, so 3.1.1 and 3.1.2 do not apply. No "free" or price wording.
- **Deployment and SDK:** iOS 15.0 minimum (meets the Spring-2027 floor, §23), Xcode 27 / iOS 27.2 SDK, UIScene lifecycle with `FlutterImplicitEngineDelegate` (no iOS 27 launch crash pattern).

## Findings: Google Play

| ID | Severity | Where | Policy | Finding | Fix |
|---|---|---|---|---|---|
| P-L1 | Low | `how_it_works_screen.dart:29`; Play screenshot 6 | Metadata (consistency), house rule "Play copy never mentions iPhone/camera" | The Android build tells the user "…or the camera's automatic exposure (iPhone)". Play has no rule against naming another platform. The text is true, but it contradicts the listing's no-camera framing in the honesty screenshot. | Same fix as B-1. |
| L-3 | Low | Merged manifest: implied `uses-feature android.hardware.location` (required) | Device catalogue reach | `ACCESS_COARSE_LOCATION` implies a required location feature, so Play filters out devices without location hardware. Manual location works, so the requirement is unnecessary. The reach impact is negligible on phones. | Optional: `<uses-feature android:name="android.hardware.location" android:required="false"/>` (and `.network`). |
| P-I1 | Info | `android/fastlane/data_safety_answers.md` | User Data / Data safety | "No data collected or shared" is **correct**. The APK has no INTERNET permission and no SDKs, and location stays on the device. No location, foreground-service, photo/video or exact-alarm declaration applies, and the merged manifest confirms it. No prominent-disclosure obligation is triggered, because nothing is collected, but onboarding page 3 discloses location and light-sensor use anyway. | Keep. Re-dump the **AAB** (not the APK) before upload. |

### Play items checked and passing
- Title 18/30, short 75/80, full 3,536/4000. No iPhone, iOS, Apple or camera wording. No price or "free". No repeated keyword blocks.
- **Metadata policy:** the icon and feature graphic carry no ranking, award or performance marks (§29). "Find the best angle" describes a feature, not a store ranking.
- **Misleading claims:** honest-accuracy paragraph present; "not a weather forecast"; "No internet connection is needed to use the meter" is true (no INTERNET permission).
- **IARC answers** (Everyone), **target audience 18+** (no Families exposure), ads No, Ad ID No, financial and health features none. All consistent with the code.
- **Target API 36**, minSdk 24, R8 on, not debuggable, geolocator's location service removed.

## 4.3(a) spam / Play repetitive-content assessment: SolarWise vs Solar Energy Meter

| | SolarWise - Solar Calculator (live, ASC 6761774468) | Solar Energy Meter |
|---|---|---|
| Function | Financial planner: typed address, roof and bill inputs → NASA POWER irradiance → five system configurations, ROI, break-even, PDF report | Live sensor meter: phone attitude + sky brightness + sun position → W, W/m², session Wh, clear-sky day |
| Inputs | Forms and wizard; network (`http`) | CoreMotion/rotation vector, camera exposure or light sensor, coarse location; no network |
| Code | Riverpod 2, fl_chart, pdf/printing, google_mobile_ads, in_app_purchase. No sensor code | Riverpod 3, own native sensor channels (Swift/Kotlin). **No shared files** (no sensor, geolocator or AVCapture code exists in SolarWise) |
| UI | Green/blue financial dashboard (£ savings hero, configuration cards, break-even chart) | Ink and gold gauge, sensor status chips, panel-angle hints |
| Name | "SolarWise - Solar Calculator" | "Solar Energy Meter" (no shared token beyond the generic "Solar") |
| Icon | Painted sky-blue scene with sun, panel, rising arrow, battery and the word "SolarWise" | Flat gold gauge arc around a sun disc on near-black, no text |
| Metadata | savings, ROI, cost, calculator, NASA | point, aim, estimate, live, irradiance. ASO deliberately keeps calculator/savings/cost out of this app's fields |
| Business model | Free + IAP + ads | Paid upfront, no IAP or ads |

**Verdict: low risk on both stores.** 4.3(a) targets apps that share a binary, template or concept with only minor differences. These two share a topic (solar), but they do different jobs, take different inputs and share no code, look or naming. Both apps are in the Utilities category, but the secondary categories differ (Finance vs Productivity). §31 name check: the ASO brief searched "Solar Energy Meter" on iTunes GB/US and found no other developer's brand of that name. Nothing to change. If a 4.3(a) notice arrives anyway, reply with this table (original code, distinct sensor functionality) before any resubmission.

## Pre-submission prerequisites (not failures of this gate; each must be true before "Submit")

1. **P-1 Privacy URL live.** `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html` must return **200 with `content-type: text/html`**. Take the URL from `AppConstants.privacyPolicyUrl` (`lib/core/constants/app_constants.dart:12-13`), not one typed by hand. It must match `ios/fastlane/metadata/*/privacy_url.txt`, the URL line in each description, and the Play listing. Today it returns 404 (repo not created). `scripts/build_privacy_html.py --check` reports up to date. The policy content matches the code: one rounded location, no location in records, camera exposure only on iPhone, light sensor on Android, backups, review counters, no network.
2. **P-2 Support/marketing URL live.** `https://solarenergymeter.froggyeye.com` must return **200** (today: does not resolve). It is used by `support_url.txt` and `marketing_url.txt` (both iOS locales), the Play contact website, and the in-app "Help and support". If the website stage cannot land it first, switch the store fields to `https://froggyeye.com` (200 today). The in-app link would then stay broken until the subdomain exists, which is a 1.5 risk, so prefer landing the subdomain.
3. **P-3 Real-device run on an iPhone release build**, after B-1 lands: `docs/TEST_PLAN.md` real-device checklist, at least step 1 (first-run location and camera prompts), step 4 (shade / camera switching between "Aim the back" and "Lay on panel"), and step 9 (camera denied, on a second launch: banner plus manual sky). Also run the review notes' indoor walkthrough verbatim, and confirm the green camera indicator goes out when leaving the Meter and when backgrounding. No crash anywhere. Run the same checklist on one Android phone (light sensor, no-light-sensor fallback if available). If anything differs from `review_information/notes.txt`, fix the notes or the code before Submit.
4. **P-4 Final builds re-verified** on the submission commit: iOS built plist keys as above, `strings App.framework/App` has no user-visible "Android"; AAB merged manifest has exactly the three permissions, no INTERNET.
5. **P-5 Screenshots** captured **after H-1**: open every PNG. iOS shows "Camera live", with no "Android" and no "Light sensor". Play shows "Light sensor live", with no "Camera" and no "iPhone". No permission banners. Headlines as in `store_assets/screenshot_specs.md`. Only the iPhone 6.9" set; no iPad set.
6. **P-6 Console declarations:** ASC App Privacy "Data Not Collected" **published** (founder click), age rating 4+, content rights No, price £2.99 (read back US/EU), China-mainland availability decision recorded. Play: Data safety "No", Ads No, Ad ID No, IARC, target audience 18+, price £2.99 (£2.49 tax-exclusive via the API).
7. **P-7 Read-back** of every uploaded text field (both iOS locales and Play en-GB) as live in the consoles: no leaked lines, no platform cross-mentions, URLs as in P-1 and P-2. The Apple submission panel lists one item (the version; there is no IAP).

## Summary

The binary-level privacy posture is clean and verified on artifacts: purpose strings match the linked APIs exactly, there is no network, the labels are correct, and there is no tracking. The store text is honest and platform-correct. Two platform-leak defects remain, the same class of defect a Play-captured set caused in Aug 2026. One is in the shipped iOS UI and its honesty screenshot: "(Android)". The other is in the iOS screenshot harness: "Light sensor live" on shot 1. Both are small Dart fixes, and both must land before the iOS binary and screenshots are produced.

Original verdict (2026-12-18, at `b039e7b`, **superseded by the re-verification below; do not act on it**): FAIL on B-1 and H-1.

---

## Re-verification of fix round 4 (2026-12-18, at `d77f492`)

The original auditor re-checked this round independently, on artifacts rebuilt from `d77f492`. The builder's notes were not taken as evidence.
- **Builds:** `flutter build ios --no-codesign` and `flutter build apk --release` both exit 0.
- **Checks:** `flutter analyze` is clean, and `flutter test` passes **365/365**.
- **Diff read:** `git diff 1d618d2..d77f492` (10 files).

### Finding by finding

| ID | Status | Evidence |
|---|---|---|
| **B-1** (2.3.10) | **Closed** | `how_it_works_screen.dart` now builds its sections per platform. iOS section 4: "The camera's automatic exposure measures how bright it is… No photo is taken". Android section 4: "The phone's light sensor measures…". The rebuilt iOS `App.framework` has no "(Android)" sentence. iOS capture 06 shows the iOS wording, and sections 1–5 are visible with no platform name. |
| **P-L1** (Play) | **Closed** | The Android variant names neither the camera nor the iPhone. |
| Two further leaks the builder found | **Closed** | `brightnessSensorIsCamera(caps)` (`sensor_source.dart`) decides by platform first, then by capability. It drives the Settings switch label ("Measure with the camera" / "…light sensor"), the Meter sky chip and the calibration hint. Before the fix, iOS showed "Light sensor" while `caps` was still loading. |
| **H-1** (2.3.3) | **Closed** | The iOS fakes are now camera-shaped: `camera: true, lightSensor: false, cameraPermission: 'granted'`, with `cameraBack`/`cameraFront` samples lit to the same 94% sky factor. Seeded reading labels come from the Meter's own `skyStatusLabel`. `screenshots_test.dart` pins "Camera live" on iOS and "Light sensor live" on Android, and fails any shot whose on-screen text contains the other platform's words. On iOS those are Android, Google and light sensor; on Android they are iPhone, iOS, Apple and camera. |
| **L-3** | **Closed** | `aapt2 dump badging`: `uses-feature-not-required` for `android.hardware.location` and `android.hardware.location.network`. |
| **L-1** | **Accepted, open (Low)** | `integration_test.framework` is still embedded and registered in the iOS release app (`_OBJC_CLASS_$_IntegrationTestPlugin`). The builder reports that excluding the pod breaks the build under Flutter 3.44. Same assessment as before: it links only UIKit, Foundation and Flutter, with no XCTest link and no required-reason API, so it is not an upload or review risk. |

### Remaining "Android" / "Light sensor" strings in the iOS `App.framework` and whether an iPhone user can see them

| String | Origin | Reachable on iPhone? |
|---|---|---|
| `_isKeyMessageFromAndroidIME`, `AndroidOverscrollIndicator` (×2), `RawKeyEventDataAndroid`, `_useAndroidScrollbar` | Flutter framework identifiers (class and field names) | **No.** These are symbol names, not UI text. |
| "Permission definitions are not found… AndroidManifest.xml on Android or the Info.plist on iOS" | geolocator's `PermissionDefinitionsNotFoundException` message | **No.** `location_service.dart:82-141` catches every geolocator error into `appLog`, which prints only under `kDebugMode`. No caught exception's text reaches a widget: banners and snackbars use hard-coded copy. The plist keys exist, so the exception cannot fire anyway. |
| "Light sensor" (1 occurrence) | `skyStatusLabel` fallback and the calibration kind name `BrightnessSensorKind.lightSensor` | **No.** `brightnessSensorIsCamera` returns true on iOS unconditionally, so the chip, switch and hint always say "Camera". The iOS native bridge emits only `kind: 'camera'` samples (`SensorsPlugin.swift:219`), so no light-sensor gain key can be created on an iPhone. iOS and Android backups do not cross platforms. |

On Android, the camera texts are equally unreachable. `SensorsBridge.kt:44` always reports `"camera" to false`, so `cameraBlocked`, the "Camera access is off" banner, "Measure with the camera" and the Rear/Front camera calibration labels cannot render.

### iOS captures (`build/screenshots/ios-467D0078-5700-4B21-BCD3-F963D4C193FF/`): all six opened

All six are 1320×2868 and pairwise distinct (md5). Status bar shows 09:41, full battery, dark appearance. No permission or compass banner appears in any shot.

| Shot | Required element (spec) | Checked |
|---|---|---|
| 01_meter | Power gauge "≈ 3.01 kW", 927 W/m² | Chips read **Location · Camera live · Compass good**. Sky factor 94%, "Measured brightness vs. a clear sky". No other-platform word. |
| 02_angle | Panel angle card | Tilt 33°, Facing 171° S, Off the sun 6°, with the hint "tilt 5° flatter and turn 7° anticlockwise". The estimate note is visible. |
| 03_forecast | "Best fixed angle for this day" with the curve above it | ≈ 26.9 kWh clear-sky curve, sunrise and sunset, best angle Tilt 15° facing 180° S ("Best for this one day only…"), and the cloudless-day disclaimer. |
| 04_session | "Estimated power" curve | "South roof, before the new panels": 2.07 kWh, average 2.76 kW, peak 3.42 kW, 45 min. These figures are consistent (2.76 kW × 0.75 h ≈ 2.07 kWh). Estimate note visible. |
| 05_panels | All three profile rows | House roof (active), Garden shed, Camper van; "Add panel" FAB. |
| 06_how_it_works | First section title | Sections 1–5 plus the start of "Limits". Section 4 is the iOS camera wording. There is no "Android" and no "light sensor". |

Against 2.3.3/2.3.10 the set passes. These are raw captures: the headline framing from `store_assets/screenshot_specs.md` is applied at stage 7, so the framed PNGs still need opening once (prerequisite P-5). The **Play set has not been captured yet**. The harness now fails any Android shot containing "camera", "iPhone", "iOS" or "Apple", but the Play PNGs still have to be opened at stage 7.

### Play side: no regression
- **Merged release manifest:** permissions are still exactly `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE` and the AndroidX dynamic-receiver signature permission. No INTERNET. targetSdk 36. The two new `uses-feature` lines are `required="false"`.
- **Store text:** fix round 4 touched no metadata. `git diff --stat` over `android/fastlane`, `ios/fastlane`, `store_assets`, `docs` and `PRIVACY_POLICY.md` is empty. Play text still contains no iPhone, iOS, camera or Apple.
- **Data safety:** "no data collected or shared" still holds.

### New risks introduced by the round
None found.
- **Screenshot-mode code:** `screenshot_mode.dart` now imports `meter_screen.dart` (for `skyStatusLabel`). That code is still gated by `screenshotModeEnabled` (`&& !kReleaseMode`), and the demo seed strings are absent from the release `App.framework`, as before.
- **Wording:** the new iOS section 4 wording ("No photo is taken: only the exposure settings are read") matches the purpose string, the description and the privacy policy.
- **Capabilities:** no new permission, plist key, framework or Runner class (`nm -u` is unchanged).

### Prerequisites update (founder decisions received 2026-12-18)
- **P-1 Privacy URL: DONE, verified live.** `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html` returns **200 `text/html; charset=utf-8`**, and the served bytes are identical to `docs/privacy_policy.html`. That URL is the string in `AppConstants.privacyPolicyUrl`. Re-check at the moment of Submit.
- **P-2 Support/marketing URL: still open.** `https://solarenergymeter.froggyeye.com` still does not resolve (curl 000 at re-verification). The founder says the subdomain is being created now. It must return 200 before Submit on either store. It is used in the iOS `support_url`/`marketing_url` for both locales, the Play contact website and the in-app "Help and support".
- **P-3 Real-device run: still open.** It must cover an iPhone release build of `d77f492` or later: TEST_PLAN steps 1, 4 and 9, plus the review notes' indoor walkthrough, the green indicator going out, and no crash. It must also cover one Android phone.
- **P-4 Final-commit build re-check: still open.** It must run on whatever commit is uploaded; `d77f492` passes today. For the AAB: three permissions, no INTERNET, the location features not required.
- **P-5 Screenshots: iOS raw set verified.** Still to do: open the framed iOS set and the Play set once captured.
- **P-6 Console:**
  - **China mainland excluded** from App Store availability (founder decision; this records release checklist item A1 as resolved).
  - Founder-only: publish the App Privacy label "Data Not Collected".
  - Remaining console entries per the answer sheets: age rating 4+, prices £2.99, Play declarations.
  - **Submit for review on both stores** is approved.
- **P-7 Read-back of the live store fields: still open.**

### Re-verification verdict
B-1, H-1, P-L1 and L-3 are closed and verified on rebuilt artifacts and real captures. Only Lows remain open (L-1 accepted, L-2 optional iPad spot-check). The open prerequisites (P-2 to P-7) gate the **Submit** click, not this compliance gate.

Verdict: PASS
