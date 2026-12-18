# App Store Connect: privacy label, age rating, export compliance (Solar Energy Meter)

App: **Solar Energy Meter** · bundle ID `com.froggyeye.solarenergymeter` · ASC app `6848908797` ·
v1.0.0 · **iPhone only** · locales **en-GB (primary)** + en-US · paid upfront, no IAP.
Written by release-manager 2026-12-18. Play counterpart: `android/fastlane/data_safety_answers.md`.

## 1. App Privacy (nutrition label): **Data Not Collected**

`ios/fastlane/app_privacy_details.json` = `DATA_NOT_COLLECTED`. Publishing it is a founder-only
console click (App Privacy > "Get Started" > "No, we do not collect data from this app" > Save >
**Publish**; the API 404s on appDataUsages).

Reasoning (from `docs/audits/security.md`, verified on the built binary):
- Apple counts data as collected only when it is transmitted off the device. The Runner imports no
  `NSURLSession`; there is no server, account, analytics, ads or crash reporting. All five plugin
  privacy manifests declare `NSPrivacyTracking=false` and no collected data types.
- Location is used on the device to compute the sun's position; one last fix is stored rounded to
  ~1 km. Camera: exposure metadata only, frames discarded unread, nothing stored or sent.
- The rating sheet (`SKStoreReviewController`) and "Rate the app" (App Store) are Apple's own
  services; the app sends them nothing.
- Tracking: **No**. No IDFA, no ATT prompt.
- `PrivacyInfo.xcprivacy`: the Runner target has none (plugin pods and Flutter ship their own).
  The Runner's Swift (`SensorsPlugin.swift`, `AppDelegate.swift`, `SceneDelegate.swift`) calls no
  required-reason API, so this is not expected to block upload (non-blocking; builder's call).

## 2. Age rating questionnaire (2025 bands 4+/9+/13+/16+/18+)

Expected result: **4+**, no override. API-ready answers: `ios/fastlane/age_rating.json`.

| Question (ASC) | Answer | Why |
|---|---|---|
| Parental controls | No | |
| Age assurance | No | |
| Unrestricted web access | No | No in-app browser; Help, support and privacy links open Safari |
| User-generated content | No | Notes and panel names stay on the device and are never shown to anyone else |
| Messaging and chat | No | |
| Advertising | No | |
| Cartoon or fantasy violence | None | |
| Realistic violence | None | |
| Prolonged graphic or sadistic realistic violence | None | |
| Guns or other weapons | None | |
| Horror or fear themes | None | |
| Profanity or crude humour | None | |
| Mature or suggestive themes | None | |
| Sexual content or nudity | None | |
| Graphic sexual content and nudity | None | |
| Alcohol, tobacco or drug use or references | None | |
| Medical or treatment information | None | |
| Health or wellness topics | No | |
| Simulated gambling | None | |
| Contests | None | |
| Gambling | No | |
| Loot boxes | No | |
| Made for Kids | No (not in the Kids category) | |

## 3. Export compliance

- `ios/Runner/Info.plist` already has `ITSAppUsesNonExemptEncryption = false` (verified with
  `plutil -p` on 2026-12-18), so builds skip the export-compliance question.
- If ASC still asks on a build: "Does your app use encryption?" = **No** (the app's own code uses
  none; it has no networking). No documentation upload needed.

## 4. App information and pricing

| Field | Value |
|---|---|
| Primary category | Utilities (`metadata/primary_category.txt`) |
| Secondary category | Productivity (`metadata/secondary_category.txt`) |
| Content rights | **No**, the app does not contain, show or access third-party content |
| Copyright | © 2026 Froggy Eye Ltd |
| Price | Base country **United Kingdom, £2.99**; automatic equalisation elsewhere; read back US (expected $2.99) and a eurozone price after saving |
| In-app purchases | None |
| Devices | iPhone only (`TARGETED_DEVICE_FAMILY = 1`): upload 6.9" iPhone screenshots only; no iPad set |
| Sign-in required | No (`review_information/demo_account_required.txt` = false) |
