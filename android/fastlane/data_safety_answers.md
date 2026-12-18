# Play Console answer sheet: Solar Energy Meter (com.froggyeye.solarenergymeter)

Play app id `4973277611096602321` (created as **Paid**), default language **en-GB** (the only
listing locale). Everything on this sheet is console-only (`supply` cannot upload it). Written
18 Dec 2026 by release-manager against `lib/`, the source manifest and the merged release manifest
recorded in `docs/audits/security.md`. Where the console's exact current wording was not checked
live, the line says **(verify wording)**: answer by meaning, not by matching the quoted text.

Facts the answers rest on (verified in code and in the built APK by the security audit):

- No analytics, ads, crash-reporting or tracking SDKs in `pubspec.yaml`; no accounts; no backend;
  no IAP / Play Billing. Persistence is `shared_preferences` on the device only.
- **The release APK has no `INTERNET` permission**, so the app cannot transmit data. Merged
  release manifest permissions: `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE` (from
  connectivity_plus: the review prompt is only requested when online) and AndroidX's signature-level
  `com.froggyeye.solarenergymeter.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.
- **None of these has a Play declaration form.** There is no `ACCESS_FINE_LOCATION`,
  `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE*` (geolocator's location service is removed with
  `tools:node="remove"`), `CAMERA`, photo/video, `USE_EXACT_ALARM`, `SCHEDULE_EXACT_ALARM`,
  `USE_FULL_SCREEN_INTENT`, `POST_NOTIFICATIONS` or `AD_ID`. **Do not file** a location-permissions,
  foreground-service, photo/video, exact-alarm or full-screen-intent declaration. If Play's release
  preview raises one, re-dump the merged manifest of the uploaded AAB first: it means a dependency
  changed, not that the form should be filled.
- Approximate location is processed on the device to compute the sun's position; one last fix is
  stored rounded to ~1 km (`GeoFix.toJson`). Light sensor and rotation vector need no permission.
- `android:allowBackup="true"` (deliberate): app data rides the user's own Google backup. OS backup
  is not developer collection.
- Re-check before submitting: `aapt2 dump permissions` (or `bundletool dump manifest`) on the final
  AAB must still show exactly the three permissions above.

---

## 1. Data safety (Policy > App content > Data safety)

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **No** |
| (Every data-type category: Location, Personal info, Photos and videos, App activity, Device or other IDs, ...) | Leave **all unchecked** |
| Privacy policy | `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html` (must return 200 `text/html` before submission) |

With "No", Play skips the encryption-in-transit and deletion questions. If the form still shows
them **(verify wording)**, answer by meaning: nothing is collected or transmitted, so there is no
data in transit and no server-side data to delete (on-device data is deleted in History or by
uninstalling).

Why "No" is right, so nobody "fixes" it later:

- **Location:** used on the device only and never transmitted (no INTERNET permission). Play counts
  data as collected only when it is transmitted off the device.
- **Sensor readings, panel profiles, sessions, readings, notes:** stored on the device only.
- **Android auto-backup:** the user's own Google backup, not developer collection.
- **In-app review / "Rate the app":** Google Play's own UI via Play Core; the app sends nothing.

## 2. Advertising ID

| Question | Answer |
|---|---|
| Does your app use advertising ID? | **No** (no `AD_ID` permission in the merged manifest) |

## 3. Ads

| Question | Answer |
|---|---|
| Does your app contain ads? | **No, my app does not contain ads** |

## 4. App access

| Question | Answer |
|---|---|
| Access | **All functionality is available without special access** (no login, no account, no paid content inside the app: it is paid upfront) |

Optional instructions box (leave empty unless the console demands text) **(verify)**:

```
No login or account. All features are available after onboarding.
Indoors or at night, the estimate is low or zero because the light sensor sees
little light or the sun is down. To see typical clear-sky figures:
1. Settings > Sky brightness: switch off "Measure with the light sensor"
   (the sky condition then defaults to "Clear sun").
2. Panels > "Add panel": rated power 400, panels 1, Tilt 35, Facing 180, Save.
3. Meter > "Panel angle": choose "Saved panel".
"Day forecast" on the Meter shows the clear-sky day for any date.
Location can be typed in Settings > Location > "Enter a location".
```

## 5. Content rating (IARC questionnaire)

| Question | Answer |
|---|---|
| Email for IARC | info@froggyeye.com |
| Category | **All other app types** (not Game; not Reference/News/Educational; not Social/Communication) **(verify wording)** |
| Violence, fear, sexuality, nudity, language, drugs, alcohol, tobacco | **No** to all |
| Crude humour, hate speech, discrimination | **No** |
| Gambling / simulated gambling / references to gambling | **No** |
| Users can interact or exchange content (chat, UGC, sharing) | **No** |
| Shares the user's physical location with other users | **No** (location never leaves the device) |
| Allows users to purchase digital goods | **No** (paid upfront; there is no in-app purchase) |
| Unrestricted internet / web browser | **No** (no in-app browser; links open the user's own browser) |
| Is the app a web browser or search engine? | **No** |

Expected result: **Everyone / PEGI 3 / USK 0** (or equivalent), no interactive elements.

## 6. Target audience and content

| Question | Answer |
|---|---|
| Target age groups | **18 and over** **(founder may also tick 16–17; never under 13)** |
| Could the app unintentionally appeal to children? | **No** (technical solar utility; no characters, games or child-oriented art) |
| Designed for Families / Teacher Approved | **Do not opt in** |

Reasoning: the buyers are homeowners and owners of portable, van and balcony panels. Students are a
secondary audience in the spec, so ticking 16–17 as well would be honest; any band under 13 pulls in
the Families policy for no benefit.

## 7. Financial features

| Question | Answer |
|---|---|
| Which financial features does your app provide? | **My app doesn't provide any financial features** (select none) **(verify wording)** |

The app has no costs, savings, tariffs, quotes or payments: it estimates watts and kWh only.

## 8. Health apps

| Question | Answer |
|---|---|
| Health features | **My app does not have any health features** (select none) |

## 9. Government apps, news, other declarations

| Declaration | Answer |
|---|---|
| Government apps | **No.** Not developed by or on behalf of a government |
| News apps | **No** (not a news app) |
| COVID-19 contact tracing / status | **No** / not applicable |
| Account deletion | Not applicable: the app has no accounts |
| Location permissions declaration | **Not filed** (coarse, foreground only; no background location) |
| Foreground service, photo/video, exact alarm, full-screen intent | **Not filed** (no such permissions) |

## 10. Store settings and listing contact

| Field | Value |
|---|---|
| App or game | **App** |
| Category | **Tools** |
| Tags | Up to five from the console list closest to solar / energy / utility tools **(verify available tags)**. No weather tags (the day view is clear-sky only, not a weather forecast) |
| Contact email | info@froggyeye.com |
| Website | https://solarenergymeter.froggyeye.com (must return 200 before submission; fallback https://froggyeye.com) |
| Phone | Leave blank (optional on Play) |
| External marketing | Leave on (default) |

## 11. Pricing and distribution (Monetise > App pricing)

From `docs/ASO.md` §6 (decision already made; do not reopen):

- United Kingdom: **£2.99** buyer price (console field is tax-inclusive). Via the API the input is
  tax-exclusive **£2.49**. Read back that the UK buyer price shows £2.99.
- United States: **$2.99** explicitly. Eurozone countries: **€2.99** explicitly. All others:
  auto-convert from the default.
- Google Play Family Library: **leave enabled**.
- In-app products / subscriptions: **none**.
- Countries: all available (founder decision; see `docs/RELEASE_CHECKLIST.md`).
- Release notes for **en-GB only** (house-facts §19): `metadata/android/en-GB/changelogs/1.txt`
  (versionCode 1 from pubspec `1.0.0+1`; if the build number is bumped before upload, rename the
  changelog file to match).

**Paid is a one-way door the other way too:** a Play paid app can be made free, but never paid again.
Do not switch it to free for any reason without founder sign-off.

## 12. Listing copy constraints (for anyone editing the Play text later)

- Never mention the camera on Play: Android reads the light sensor; the Android camera fallback is not
  built.
- No price, "free", "best", "#1", "accurate", "precise", "professional", "certified", "calibrated" or
  "measure" as a claim about watts; every figure is an "estimate".
