# Solar Energy Meter 1.0.0: release checklist

Written by release-manager (stage 5b), 2026-12-18. ASC app `6848908797`, Play app
`4973277611096602321` (Paid), bundle/package `com.froggyeye.solarenergymeter`, pubspec `1.0.0+1`.
Paid upfront £2.99, no IAP, no ads. iPhone only. Locales: iOS en-GB (primary) + en-US; Play en-GB.

Answer sheets: `ios/fastlane/app_store_answers.md` (Apple label, age rating, export compliance),
`ios/fastlane/age_rating.json`, `android/fastlane/data_safety_answers.md` (every Play declaration).

## A. Founder decisions still open

1. **China mainland availability (Apple).** App Store Connect currently shows notices that new apps
   distributed in mainland China need an AIGC services declaration and a security assessment.
   **Recommended: exclude China mainland** in Pricing and Availability (the app has no AI features,
   but the paperwork applies to distribution there and a £2.99 English-only utility gains nothing
   from it). All other countries and regions: available. Decision needed: confirm exclusion.
2. **Play availability.** Recommended: all countries (no China storefront on Play anyway).
3. **Play target audience.** Recommended 18+ only; ticking 16–17 too is also honest (students are a
   secondary audience). Never under 13.

Nothing else here is a founder decision: price, categories and copy come from `docs/ASO.md` and
`docs/audits/monetisation.md`.

## B. Must be true before either submission

- [ ] **Privacy policy live:** create `mksoft-ltd/solar_energy_meter`, push, enable Pages, then
      confirm the URL taken from `AppConstants.privacyPolicyUrl` returns **200 `text/html`**.
      (Today: repo does not exist, URL 404s.) Steps for stage 7:
      1. `python3 scripts/build_privacy_html.py --check` (must print "up to date").
      2. `gh repo create mksoft-ltd/solar_energy_meter --public --source . --push`
         (confirm public is intended: the house pattern serves Pages from the app repo; if the repo
         must stay private, Pages needs a paid plan or a separate public pages repo).
      3. `gh api -X POST repos/mksoft-ltd/solar_energy_meter/pages -f 'source[branch]=main' -f 'source[path]=/docs'`
      4. Wait for the build, then
         `curl -sI "$(grep -A1 privacyPolicyUrl lib/core/constants/app_constants.dart | grep -o 'https[^'"'"']*')"`
         → `HTTP/2 200`, `content-type: text/html`.
- [ ] **Support/marketing URL live:** `https://solarenergymeter.froggyeye.com` does **not resolve
      today** (curl 000 on 2026-12-18). Website stage must create the subdomain
      (`scripts/create_subdomain.py` in the site repo) and deploy the page. It is in the app
      (`AppConstants.supportUrl`, Settings > Help and support), in both stores' metadata and in the
      Play contact website. If it cannot be live in time, switch the metadata URLs to
      `https://froggyeye.com` (200 today) and note that the in-app link still points at the
      subdomain.
- [ ] **Real-device checklist owed** (`docs/TEST_PLAN.md` "Real-device checklist", ~10 min outdoors on
      one iPhone and one Android phone). Code review flagged steps **4 (shade / camera switching)** and
      **9 (permission denial, on a second launch)** as owed on iPhone; the camera and motion paths
      cannot run on the simulator. The review notes promise behaviour from step 9 (camera-off banner
      and manual sky) and the indoor walkthrough: run those two paths on a real iPhone release build.
- [ ] `flutter build ios` / `flutter build appbundle --release` on the final commit; re-dump the
      merged manifest of the AAB (exactly `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE`, the
      AndroidX dynamic-receiver permission; no `INTERNET`).
- [ ] Android upload keystore + `key.properties` (publish stage; gradle already wired). Before
      generating, check `android/app/upload-keystore.jks` does not already exist (house-facts §30).
- [ ] Screenshots: 6 per store from `store_assets/screenshot_specs.md`, iPhone 6.9" only (no iPad
      set), Play phone set + feature graphic. OCR the Play set for "camera" (the meter shows a
      "Camera"/"Light sensor" chip; the Android capture must read "Light sensor").

## C. Export compliance

- `ITSAppUsesNonExemptEncryption = false` is **already in `ios/Runner/Info.plist`** (verified
  `plutil -p`, 2026-12-18). Nothing for the builder to add. If ASC still asks on the build:
  "uses encryption" = **No**.

## D. App Store Connect entries

| Item | Value / file |
|---|---|
| Name (en-GB, en-US) | `Solar Energy Meter` (18/30) |
| Subtitle | `Estimate panel output & angle` (29/30) |
| Keywords en-GB | `metadata/en-GB/keywords.txt` (95/100) |
| Keywords en-US | `metadata/en-US/keywords.txt` (90/100) |
| Promotional text | 151/170, both locales |
| Description | en-GB 3,498/4000, en-US 3,491/4000 (with newlines) |
| What's New | `release_notes.txt` (196). ASC does not take What's New on an app's **first** version: if `deliver` rejects it, skip the field for 1.0.0 |
| Support / marketing URL | `https://solarenergymeter.froggyeye.com` (see B) |
| Privacy policy URL | `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html` |
| Categories | Utilities / Productivity |
| Copyright | © 2026 Froggy Eye Ltd |
| Age rating | 4+ (`age_rating.json`) |
| Content rights | No third-party content |
| Review contact | Kevin Lam, info@froggyeye.com, +447415533188; no demo account |
| Review notes | `metadata/review_information/notes.txt` (3,416/4000) |

**Pricing and Availability** (`docs/ASO.md` §6):
- Base country **United Kingdom**, price **£2.99** (API: `appPriceSchedule`, `baseTerritory=GBR`,
  the GBR `appPricePoint` with `customerPrice` `2.99`).
- Automatic equalisation for other storefronts; **read back** the US price (expected $2.99) and a
  eurozone price after saving.
- Availability: all countries and regions **except China mainland** (pending decision A1).
- Family Sharing: automatic for paid apps, nothing to set. In-app purchases: **none**.

## E. Google Play Console entries

| Item | Value / file |
|---|---|
| Title | `Solar Energy Meter` (18/30) |
| Short description | 75/80 |
| Full description | 3,535/4000 (with newlines); no camera mention |
| Changelog | `changelogs/1.txt` (196/500), en-GB only; rename if versionCode changes |
| Category | Tools; tags per `data_safety_answers.md` §10 |
| Declarations | all per `data_safety_answers.md` (Data safety: no data collected or shared; Ads: no; Ad ID: no; App access: all functionality available; IARC: All other app types → Everyone; Target audience 18+; Financial/Health/Government: none) |

**App pricing** (record is already Paid; `docs/ASO.md` §6):
- UK **£2.99** in the console (tax-inclusive); API input **£2.49** tax-exclusive. Read back £2.99.
- US **$2.99** explicitly, eurozone **€2.99** explicitly, others auto-convert.
- Family Library: leave enabled. In-app products: none. Never switch to free without founder sign-off.

## F. Founder-only clicks

- [ ] ASC **App Privacy**: "No, we do not collect data" → Save → **Publish** (API cannot).
- [ ] ASC 2FA login if no session is alive for the console steps (record creation is done).
- [ ] Decision A1 (China mainland) and A3 (Play audience band) if not accepting the defaults.

Everything else (price, availability, age rating, build attach, Play declarations, submission) is
automatable per the store-publisher playbook.

## G. Last read-back before pressing submit

- [ ] Re-read every store text field as uploaded (both locales on iOS) for leaked assistant/chat
      lines, markdown, price, "free", "best", "accurate", "professional", "certified", "#1",
      "SolarWise"; iOS text must not mention Android; Play text must not mention the camera.
- [ ] Privacy policy and support URL return 200 at the moment of submission.
- [ ] Apple submission panel lists **1 item** (the version; there is no IAP).
