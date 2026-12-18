# Security audit: Solar Energy Meter (stage 4b)

Auditor: mobile-security-auditor · Date: 2026-12-18 · Commit audited: `d073bb4` (fix round `476aa0f` included)

Scope: `lib/`, `android/app/src/main/kotlin/.../{MainActivity,SensorsBridge}.kt`, `ios/Runner/{SensorsPlugin,AppDelegate,SceneDelegate}.swift`, source and **merged** AndroidManifest, `Info.plist`, `Podfile`/`Podfile.lock`, `android/app/build.gradle.kts`, `pubspec.yaml`/`pubspec.lock`, `.gitignore`s, full git history.

Calibration: paid-upfront, local-first, no accounts, no backend, no IAP, no ads, no analytics. The app makes no network calls of its own. Findings are rated for that threat model.

## Security risk level

**Low.** There are no Critical, High or Medium findings. Two Low findings concern how precise the stored location is and what gets backed up. Both are small hardening changes and neither blocks release.

## Evidence from the built artifacts

**Android.** I ran `flutter build apk --release` on the current tree (exit 0) and dumped the merged manifest with `aapt2 dump xmltree`.

| Claim | Verified | Evidence |
|---|---|---|
| No `INTERNET` permission | **Yes** | The merged manifest's only permissions are `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE` (from connectivity_plus) and AndroidX's signature-level `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. There is no `INTERNET`, no `ACCESS_FINE_LOCATION` and no `ACCESS_BACKGROUND_LOCATION`. |
| Geolocator background service removed | **Yes** | The merged manifest has no `GeolocatorLocationService` and no `FOREGROUND_SERVICE*` permission. `tools:node="remove"` works. |
| Release hardening | **Yes** | No `android:debuggable`. No `usesCleartextTraffic` (the default is false at targetSdk 36, and the app has no INTERNET permission anyway). `isMinifyEnabled`/`isShrinkResources` are true (`build.gradle.kts:52-53`), and the dex is R8-obfuscated (short class names). Only `MainActivity` keeps its name. |
| Exported components | OK | `MainActivity` is exported (launcher). `ProfileInstallReceiver` is exported but guarded by `android.permission.DUMP`. Everything else is `exported=false`. |
| No network or tracking code in dex | **Yes** | `dexdump` lists 1,286 classes. None belong to Firebase, Clearcut, Firelog, datatransport, OkHttp, ads or analytics. GMS classes present: `location.*`, `common.api.*` and `GoogleSignInAccount`, a stub that play-services-base always carries. Play Core classes come from in_app_review. The dex contains exactly one app-built URL, `https://play.google.com/store/apps/details?id=` (in_app_review's store fallback). |
| Dart snapshot (`libapp.so`) | OK | The only app URLs are the privacy-policy and support constants, which open in the external browser via `url_launcher`. The snapshot contains no `HttpClient`. `appLog` is `kDebugMode`-only, and the `[solar]` log tag occurs 0 times in release. |
| SCREENSHOT_MODE cannot activate in release | **Yes** | `screenshot_mode.dart:24`: `_requested && !kReleaseMode`, which constant-folds to false. To test this directly I built a release APK **with** `--dart-define=SCREENSHOT_MODE=true` (arm64, split-per-abi, deleted afterwards). Its `libapp.so` contains **0** of the seed strings (`demo-roof`, `Garden shed`, `Campsite pitch`, `South roof`), so the seed and fake sensors are tree-shaken. As a positive control, the privacy URL string is still found in the same file. |

**iOS.** I inspected `build/ios/iphoneos/Runner.app` (built 01:30). Since that build, `git diff 004e617..HEAD` shows only icon and pbxproj icon/pod wiring changes under `ios/`. There are no Swift, Info.plist or Podfile setting changes, so the binary is representative.

| Claim | Verified | Evidence |
|---|---|---|
| "Always" location path compiled out | **Yes** | `strings` on `geolocator_apple.framework/geolocator_apple` finds `requestWhenInUseAuthorization` and `requestTemporaryFullAccuracy*`, and **no** `requestAlwaysAuthorization`. `BYPASS_PERMISSION_LOCATION_ALWAYS=1` appears 3× in `Pods.xcodeproj`. No `allowsBackgroundLocationUpdates` or significant-change symbols. |
| Purpose strings match linked APIs | **Yes** | `nm -u Runner` imports `AVCaptureDevice`, `AVCaptureDeviceInput`, `AVCaptureSession`, `AVCaptureVideoDataOutput`, `CLLocationManager` and `CMMotionManager`. No binary in the bundle references `AVCapturePhotoOutput`, `AVCaptureMovieFileOutput`, `PHPhotoLibrary`, microphone/`AVAudioSession` record APIs, contacts, calendars, Bluetooth, `NSURLSession` or `ASIdentifierManager`. The declared strings, `NSCameraUsageDescription` and `NSLocationWhenInUseUsageDescription`, are exactly what the binary needs. Motion (CMMotionManager device motion) requires no purpose string. The dev-only `integration_test` pod is **not** embedded in the release bundle. |
| SDK privacy manifests | OK | All 5 plugin `PrivacyInfo.xcprivacy` files plus Flutter's declare `NSPrivacyTracking=false` and **no** `NSPrivacyCollectedDataTypes`. Required-reason APIs: UserDefaults (shared_preferences), FileTimestamp and SystemBootTime (Flutter). |
| ATS / encryption | OK | No `NSAppTransportSecurity` exceptions. `ITSAppUsesNonExemptEncryption=false` is correct because the app has no networking of its own. |

**Camera frames (iOS, `SensorsPlugin.swift:136-188`).** The `AVCaptureSession` has a single `AVCaptureVideoDataOutput`, with no preview layer, photo output or movie output. `captureOutput(_:didOutput:from:)` never touches `sampleBuffer`. It reads only `AVCaptureDevice` exposure properties (ISO, duration, aperture, target offset), rate-limited to 4 Hz, and sends them over a local EventChannel. Frames are dropped when the delegate returns. Nothing is written to disk or sent anywhere. The session stops on `onCancel`. On the Dart side, sensors are gated by `AppLifecycleListener` and `sensorDemandProvider`, so the camera runs only while a measuring screen is in the foreground. **Claim verified.**

**Android sensors (`SensorsBridge.kt`).** The bridge uses the rotation vector and light sensors, which need no permission. The `declination` method computes `GeomagneticField` on-device. No storage and no IPC beyond the Flutter channel.

**Secrets and signing.** Across `git log --all --name-only` there is no `key.properties`, `*.jks`, `*.keystore`, `.p8`/`.p12`, `.env`, `google-services.json` or `GoogleService-Info.plist` in any commit. `git grep` over every revision finds no API-key, token, private-key or AWS/Google-key patterns. `android/.gitignore` ignores `key.properties` (line 12) and `**/*.jks` (line 14); `git check-ignore` confirms both `android/key.properties` and `android/app/upload-keystore.jks`. As expected, there is no upload keystore yet (stage 7); this is not a finding.

**Dependencies.** All 89 pub packages come from pub.dev, with no git or path pins: geolocator 14.0.1 (android 5.3.1, apple 2.5.0), connectivity_plus 7.3.2, in_app_review 2.0.12, url_launcher 6.3.3, shared_preferences 2.5.6, go_router 18.2.1, flutter_riverpod 3.5.0. iOS uses CocoaPods, all from local `.symlinks`. I know of no advisories against these versions. There are no ad, analytics or crash SDKs.

## What is persisted, and where

There is a single store: `SharedPreferences`. On Android that is `shared_prefs/FlutterSharedPreferences.xml`; on iOS it is the `NSUserDefaults` plist in the app container. It is not encrypted, which is appropriate because nothing in it is a credential or secret.

| Key | Contents | Sensitivity |
|---|---|---|
| `settings.v1` | Preferences. **If the user types one**, it also holds a manual lat/lon/alt at the precision typed. | Low to moderate, because a typed location can be a home address. |
| `profiles.v1` | Panel names and specs. | Low |
| `sessions.v1` (max 200), `readings.v1` (max 500) | Power, irradiance and angle values, timestamps, free-text note, profile name. **No coordinates.** | Low |
| `location.lastFix.v1` | The **single** last fix {lat, lon, alt, t}. It is overwritten on each fix, so there is no history (`sensor_providers.dart:250-252`). | Low to moderate (see SEC-1) |
| `review.*` | Launch counts and dates. | None |

Robustness of persisted JSON: `LocalStore.readJson` catches `FormatException`. Every `fromJson` type-checks its fields (`is num`/`is String`, with try/catch in `records.dart`), and writes are encode-first. Corrupt data degrades to defaults rather than crashing. No path imports JSON from outside the app: there is no export, import, share sheet or file picker (CSV export is listed as out of scope in the spec). Nothing is written to temp or cache directories.

## Vulnerabilities found

### SEC-1: Stored location can be more precise than "approximate" on iOS (Low)

- **Affected component:** `ios/Runner/Info.plist` (no `NSLocationDefaultAccuracyReduced`), `lib/features/sensors/data/location_service.dart:97-123`, `lib/features/sensors/presentation/sensor_providers.dart:250-252`.
- **Description:** On Android, the manifest grants only `ACCESS_COARSE_LOCATION`, so every fix is OS-obfuscated to about 2 km. On iOS the plist does not request reduced accuracy, so a user who leaves the system prompt's "Precise: On" toggle as it is grants full accuracy. `LocationAccuracy.low` maps to `kCLLocationAccuracyKilometer` (geolocator_apple `LocationAccuracyMapper.m:19`), which is only a *desired* accuracy. More importantly, the fallback `Geolocator.getLastKnownPosition()` (`location_service.dart:112`) returns `CLLocationManager.location`, the device's most recent cached fix, which can be GPS-precise from another app's use. Whatever comes back is stored at full `double` precision in `NSUserDefaults`, and `NSUserDefaults` is included in iCloud and Finder backups. The purpose string promises "your approximate location".
- **Exploit scenario:** Someone with access to an unencrypted Finder backup, a forensic image or a jailbroken device reads `location.lastFix.v1` and gets the user's position to within metres at the last time they used the app, typically their home or roof. The impact is bounded: there is one point with no history, it is never transmitted, and getting it requires device or backup access.
- **Fix (two lines of intent; both recommended):**
  1. Add the following to `Info.plist`, so iOS shows "Precise: Off" by default and the app is only ever given approximate fixes. This also makes the purpose string literally true. CoreMotion's true-north frame still works under reduced accuracy, because authorisation is still `authorizedWhenInUse`.
     ```xml
     <key>NSLocationDefaultAccuracyReduced</key>
     <true/>
     ```
  2. Round coordinates before they are stored. A 0.01° change in latitude or longitude (about 1.1 km) moves the sun's computed position by roughly 0.01°, which is far below the model's error. The rounding belongs in `GeoFix.toJson` (`location_service.dart:26-31`) so that every writer gets it:
     ```dart
     double _q(double v) => (v * 100).roundToDouble() / 100; // ~1.1 km
     Map<String, Object> toJson() => <String, Object>{
       'lat': _q(lat), 'lon': _q(lon), 'alt': altM.roundToDouble(),
       't': time.millisecondsSinceEpoch,
     };
     ```
     Optionally do the same for the manual location in `AppSettings.toJson`. A typed 3-decimal coordinate loses nothing useful.

### SEC-2: Android auto-backup is on by default with no rules (Low)

- **Affected component:** `android/app/src/main/AndroidManifest.xml:7-10` (no `android:allowBackup`, `android:fullBackupContent` or `android:dataExtractionRules`). I confirmed this in the merged manifest.
- **Description:** With the defaults, `FlutterSharedPreferences.xml` goes to Google Drive auto-backup (end-to-end encrypted with the screen lock on Android 9+) and to device-to-device transfer. That means `location.lastFix.v1`, any manually typed location, panel profiles, and session/reading notes all leave the device inside the user's own Google backup. This is not developer collection: Play's Data safety form does not count the OS backup. It is still an undocumented copy, and it contradicts the in-app line "Everything stays on this phone" (`settings_screen.dart:232`) in its strictest reading.
- **Exploit scenario:** If the user's Google account is compromised, the restored app data gives an attacker the last approximate location and any typed home coordinates. The impact is minimal after SEC-1 rounding.
- **Fix (choose one; this is a product decision):**
  - **Recommended:** keep backup, because restoring panel profiles and history on a new phone is a real user benefit. Ship SEC-1's rounding so that what is backed up is about 1 km coarse, and have the privacy policy say that app data is included in the user's own device backup. Make the choice explicit in the manifest so it reads as deliberate: `android:allowBackup="true"`.
  - **Alternative:** set `android:allowBackup="false"` and add a `data_extraction_rules.xml` that excludes `sharedpref` from both `cloud-backup` and `device-transfer`, and adjust the in-app copy if needed. Note that Android 12+ D2D ignores `allowBackup=false` unless `dataExtractionRules` also excludes the data.

### SEC-3: Privacy-policy URL is currently 404 (Info; owned by the release stage)

- `AppConstants.privacyPolicyUrl` (`lib/core/constants/app_constants.dart:15-16`) returns `HTTP/2 404` today (`curl -I`). This is already on the spec's release checklist (`docs/PRODUCT_SPEC.md:225`). At release, fetch the URL taken from the constant and confirm it serves rendered `text/html`, not raw Markdown or `text/plain` (Apple 5.1.1(i)). It must describe exactly the data flows in this file: on-device only, approximate location, camera exposure metadata only, OS backup.

### SEC-4: No Dart obfuscation and no licence check on a paid APK (Info)

- The R8 pass obfuscates Kotlin and Java, but Dart symbols are not obfuscated (`--obfuscate --split-debug-info` is not used). The app contains no secrets, so reverse engineering exposes only the solar model. As with any paid app without Play licensing or Integrity checks, a sideloaded APK copy will run. For a £2.99 local utility this is accepted risk. Optionally build the AAB with `--obfuscate --split-debug-info=build/symbols`, and keep the symbols out of git: `app.*.symbols` is already ignored.

### SEC-5: Persisted numeric values are type-checked but not range-checked (Info)

- `PanelSpec.fromJson` (`lib/features/solar/domain/panel_output.dart:86-97`) and `AppSettings.fromJson` accept any number, for example a negative `panelCount`. Only the app writes this store, and no import path exists, so this is not attacker-reachable. Note it for the day CSV export/import (spec §out-of-scope) lands: at that point, validate ranges at the parse boundary.

### Observation (pipeline, not a finding)

- My first `flutter build apk --release` failed with `package dev.flutter.plugins.integration_test does not exist` in `GeneratedPluginRegistrant.java`: a concurrent debug or integration build had regenerated the registrant with dev plugins. A clean retry succeeded. Serialise release builds across concurrent lanes.

## Security best practices (beyond the fixes)

- Keep `ACCESS_NETWORK_STATE` justified, or drop connectivity_plus. Its only use is not asking for a review while offline (`review_prompter.dart:61-75`). `in_app_review` already fails quietly offline, so removing the dependency removes one permission and one pod.
- When CSV export ships, write files to an app-named subdirectory of temp, delete them after the share sheet completes, and do not include coordinates unless the user opts in.
- Re-run the merged-manifest and `strings`/`nm` checks above on the final signed AAB and IPA at the publish stage. Artifacts, not source, are what the stores scan.

## Facts for the privacy label / Data safety form

- **App Store privacy label:** **Data Not Collected.** The app transmits nothing: it has no network code, and the SDK manifests declare no collected types and no tracking. Location and camera use are on-device only, and Apple counts only data sent off the device. `NSPrivacyTracking` is false everywhere. No ATT prompt is needed.
- **Play Data safety:** **No data collected, no data shared.** The release APK has no INTERNET permission, so the app physically cannot send data. Approximate location is processed on-device only, and Android auto-backup to the user's own Google account is not developer collection. "Data is encrypted in transit" is not applicable because nothing is transmitted. "Users can request deletion": there is no account and no server data. Data is deleted on uninstall, and sessions and readings can be deleted in-app.
- **Permissions to explain:** Android `ACCESS_COARSE_LOCATION` (sun position), `ACCESS_NETWORK_STATE` (review prompt only when online). iOS location (when in use, approximate) and camera (exposure metadata only; no photo or video is captured, shown or saved).

Verdict: PASS
