# Monetisation and reviews audit: Solar Energy Meter

Stage 4c (growth-monetization). Date: 2026-12-18. Read-only on product code.

Founder decision under audit: **paid upfront £2.99, no IAP, no ads, no free tier**,
iPhone (`TARGETED_DEVICE_FAMILY = 1`) + Android phones. Play record
`4973277611096602321` was created as Paid. ASC record not yet created.

Evidence sources: the repo at HEAD `d073bb4`, `flutter test test/review`, the
iTunes Search/Lookup API (country=gb, plus country=us for one cross-check),
apps.apple.com GB product pages, and Google Play GB listing pages (JSON-LD
price, install band, "Contains ads" / "In-app purchases" markers), all pulled
2026-12-18.

---

## 1. Price sanity: £2.99

### Own listing (stage-0 check)
- `itunes.apple.com/lookup?bundleId=com.froggyeye.solarenergymeter&country=gb` → `resultCount 0` (not live on iOS).
- `play.google.com/store/apps/details?id=com.froggyeye.solarenergymeter` → stub page, not public. Nothing has been sold yet, so the price is still freely changeable on both stores; on Play, the only change that cannot be undone is a move from paid to free.
- Sibling app found: **SolarWise - Solar Calculator** (Froggy Eye Ltd, iOS id 6761774468, free with IAPs of £1.99 and £9.99). It has a different job (a pre-purchase solar *calculator*, where this app is an on-site sensor *meter*), and BRAND.md already keeps the two visually distinct. It's a cross-promotion opportunity, not a conflict.

### Direct paid comparables (same job: estimate a panel's output or aim it)

| App | Store | Price (GB) | Signal | Notes |
|---|---|---|---|---|
| Solar Meter solar power tool (VisTech, id 1047880363) | iOS | **£2.99** | 1 rating (1.0), last update 2021-08-22 | Closest functional analogue: "calculate, estimate and visualize solar power ... of a solar panel at specific location". Abandoned on iOS |
| SolarMeter solar panel planner (`com.vistechprojects.solarmeter`) | Play | **£4.99** | 1K+ installs, 100 ratings | Same product on Android. About ten years of paid sales has reached only 1K+ installs |
| Energy Meter - Solar PV (Heiko Pruessing, id 989638672) | iOS | **£3.99** | 0 ratings | A different job: a live monitor for SMA inverters. It matches on name only |
| Solar Panel Angle Calculator (Netflowers) | iOS / Play | **£1.99 / £1.69** | 0 ratings / 0+ installs | Released Aug 2026, portable-panel tilt |
| TiltCraft - Solar Panel Aimer (`com.directivecraft.tiltcraft`) | Play | **£2.79** | 0+ installs | Sensor aimer |
| Solar Panels Aligner Pro (`com.kidshandprint...`) | Play | **£2.69** | 1+ installs | Sensor aimer |
| Solar Panel Calculator Plus (id 1358184660) | iOS | **£2.99** | 3 ratings | Off-grid sizing |
| Sun Seeker (Ajnaware) | iOS / Play | **£11.99 / £7.99** | 1,764 ratings / 50K+ installs | Premium sun-path ceiling, built on 15 years of brand. Not a like-for-like comparison |

The paid band for this niche is **£1.69 to £4.99**, with most apps clustered at £2.69 to £2.99.
£2.99 sits in the middle of it, matches the closest analogue on iOS, and undercuts it by £2 on Play.

### Strong free competitors (the actual threat to a paid app)

| App | Store | Model | Reach |
|---|---|---|---|
| Solar Calibrator: PV Installer (`dev.fawzi.solar`) | Play | **Free, no ads, no IAP** | **1M+ installs**, 1,651 ratings |
| Solar & Sun Position Tracker (`com.kraph.solarsunposition`) | Play | Free + ads + IAP | 1M+, 1,870 ratings |
| Solar Spotter & PV Calculator (`com.expressway.solarspot.yp`) | Play | Free + ads + IAP | 500K+, 1,030 ratings |
| Opti Solar: Panel Angle (`com.fredz.optimanglesolaire`) | Play | Free + IAP | 5K+ |
| Sun position and path (id 1502500167) | iOS | Free + IAP (£1.99) | 702 ratings |
| PV Optimizer & Solar compass (id 971828374) | iOS | Free + IAP (£0.99) | 49 ratings |
| PV Solar Tilt (id 1492982128) | iOS | Free + IAP (up to £14.99) | 16 ratings |
| Sun Hours for Solar Panels (id 6773940001) | iOS | Free + IAP (£0.99 to £29.99) | 29 ratings |

Every high-reach app in the category is free to download. On Play, a free tool with no ads and no IAP
(Solar Calibrator) holds 1M+ installs, which is a real ceiling on paid conversion there.
The iOS side has no strong free sensor meter: the free iOS apps are angle calculators, forecasts or
inverter companions. So the "measure at this spot with the phone's sensors" shelf is weakly held on iOS.

### Recommendation: **KEEP £2.99**
- It is in the market band and matches the closest analogue on iOS.
- The app launches with zero ratings. Raising to £3.99 would add friction exactly when the
  first reviews matter most, and the only £3.99 comparable is a different product.
- Lowering to £1.99 earns about £0.67 less per sale (after the 15% commission) and would not
  make the app competitive with the free Play apps anyway. A price cut does not close a free-vs-paid gap.
- Apple and Play price **decreases** on a paid app take effect without user consent. A temporary
  launch discount (for example £1.99 for week one) is therefore available later as a lever and does not
  need deciding now.

### What paid upfront honestly costs
- **Volume.** Paid-upfront utilities typically convert store-page visitors at a fraction of a free
  app's install rate. A 5 to 10x lower download count is a fair planning assumption. The closest
  analogue proves the point: VisTech's paid SolarMeter has 1K+ Play installs after roughly a decade.
  The portfolio's own history agrees: per the Aug 2026 store-analytics notes, the fleet does about
  10 iOS downloads a day in total, and **Play had recorded zero paid orders across the portfolio**.
  Expect Play revenue here to be close to zero, with iOS carrying the app.
- **Ratings flywheel.** Fewer installs means fewer ratings, which means weaker ranking. This is why the
  review prompt (section 6) matters more than usual.
- **Rough projection (iOS-led).** 0.5 to 2 sales a day × £2.99 × 0.85 (Small Business Program) is about
  £1.27 to £5.08 a day, or **about £40 to £155 a month** gross after commission, before UK VAT on UK
  sales (Apple remits it, so net proceeds per UK sale are about £2.12). Treat this as an order of
  magnitude, not a forecast.
- **The alternative,** free download + a £2.99 one-time unlock (house `in_app_purchase`
  non-consumable), would very likely get more installs and more ratings. It needs IAP code, a free/paid
  gate design and console products, so it is a v1.1 change, not a launch change.
- **Irreversibility (house-facts §18).** On Play, a paid app can be made free once and can never be
  made paid again. Creating the Play record as Paid preserves the option, which is correct. Converting later is a
  **founder confirmation, never a default**. It would also need a grandfathering plan for existing
  buyers:
  - **iOS:** `AppTransaction.originalAppVersion` identifies paid-era buyers, so they can be unlocked automatically.
  - **Play:** there is no equivalent record of a paid-app purchase once the app is free. Paid-era buyers
    would need a licensing check (LVL / Play Integrity licensing verdict) shipped *before* the
    switch, or they lose what they paid for.
  - **Before deciding,** check ASC Sales and Trends (lifetime units) and Play order history.

---

## 2. Free/paid split: n/a as built (confirmed)

- No paywall, gate, entitlement or "pro" flag exists anywhere in `lib/`. A case-insensitive search
  for `purchase|premium|unlock|subscri|paywall|price|£|\$[0-9]|tip|donat|admob|google_mobile_ads|revenuecat`
  across `lib/` finds only non-monetisation identifiers (Dart record accessors `.$1`/`.$2`,
  `Icons.privacy_tip_outlined`, "SF Pro" in a font comment).
- `pubspec.yaml:30-40`, the dependencies are `flutter_riverpod, go_router, shared_preferences, geolocator,
  connectivity_plus, in_app_review, url_launcher`. **No `in_app_purchase`, no `google_mobile_ads`,
  no RevenueCat.**
- `pubspec.lock` lists only `in_app_review` / `in_app_review_platform_interface` (lines 266, 274)
  among store packages. There is no transitive billing or ads package.
- `android/app/src/main/AndroidManifest.xml` has no `com.android.vending.BILLING`. `ios/Runner/Info.plist`
  has no `GADApplicationIdentifier` or `SKAdNetworkItems`, so the iOS ad health checks do not apply.
- `docs/PRODUCT_SPEC.md:22` reads "Paid upfront £2.99. No IAP, no ads, no paywall. All features for
  everyone." The code matches the spec.

## 3. Paywall honesty: n/a (confirmed)

The app has no purchase UI, no restore button, and no hard-coded price or currency string (same
search as section 2). The store listing alone sets the price, so localised pricing cannot drift
from in-app copy. Metadata stage note: the store description must not state a price either.

## 4. Store settings for £2.99

**App Store Connect (Pricing and Availability)**
- Base country/region: **United Kingdom**, price point **£2.99**. With the API, set the
  `appPriceSchedule` with `baseTerritory = GBR` and the GBR `appPricePoint` whose `customerPrice` is
  `2.99`. Apple's UK customer prices are VAT-inclusive, so £2.99 is the shelf price.
- Leave Apple's automatic equalisation on for other storefronts (US expected around $2.99). After setting,
  **read back** the US and EU prices rather than assuming.
- No "tier" to choose: Apple uses price points now. A later price **decrease** is safe and schedulable.
- **Family Sharing:** paid apps are shareable via Family Sharing **automatically on iOS**. The
  per-product Family Sharing toggle exists only for IAPs and subscriptions, and this app has none.
  **Nothing to set.**
- Availability: all territories is fine (the model is location-driven and works worldwide).

**Google Play Console (Monetise → App pricing)**
- The record is already Paid. Set the default price so the **UK buyer price is £2.99**.
  - **Console UI:** the UK row is tax-inclusive. Enter or verify **£2.99** there.
  - **API** (`convertRegionPrices` / pricing calls): input is **tax-exclusive**, so feed
    **£2.49** (2.99 / 1.2 = 2.4917), per house-facts §18. Then read back the UK buyer price and confirm £2.99.
- Price parity is a decision, not a default. Play's auto-conversion produces non-round prices
  abroad (for example US $3.79-style figures). **Recommendation:** set **US $2.99** and **eurozone €2.99**
  explicitly for parity with Apple, and let other countries auto-convert.
- Family Library: Play makes paid apps eligible by default unless the developer opts out
  (Console: Pricing → "Google Play Family Library"). Recommendation: **leave it on**, to match iOS.
- A merchant/payments profile already exists (house-facts §2). No new business setup is needed.

## 5. Tip box: none (confirmed)

The same search as section 2 finds no tip, donate or support-the-developer purchase, and no IAP plugin to
power one. This matches the house default (NO). Pairing a paid upfront app with a tip jar would also read as
double-dipping.

## 6. Customer reviews

### Test run
```
$ flutter test test/review
00:00 +16: All tests passed!
```
(16 tests in `test/review/review_prompter_test.dart`.) The Settings row is also covered by
`test/widgets/screens_test.dart:64-78` and `test/widgets/screens_flows_test.dart:561-570`.

### Checklist

| Requirement | Status | Evidence |
|---|---|---|
| `in_app_review` native API only | PASS | `review_prompter.dart:3`, `:31`, `:40` (`InAppReview.instance.isAvailable/requestReview`); `pubspec.yaml:39` |
| No custom pre-prompt ("Enjoying the app?") | PASS | `maybeAsk` goes straight from policy to `requestReview()` (`:168-193`). No dialog in `lib/` |
| No review gating (sentiment routing) | PASS | Nothing branches on sentiment. Doc comment `:15-18` |
| Asked only at a value moment: after saving a session | PASS | Single call site `meter_screen.dart:704-708`, reached only after the user taps save in the summary sheet (`:686-696`), `sessions.add` completes, and the "Session saved" snackbar shows. `ReviewMoment` has one value, `sessionSaved` (`review_prompter.dart:13`) |
| Never on launch | PASS | `main.dart:39-41` only calls `recordLaunch()` (a counter). No ask path at startup |
| Never mid-measurement | PASS | `measuring` blocks (`:101`, read from `recordingProvider` at `:176`). Tested at `test:49`, `:211-220` |
| Never after an error | PASS | If `sessions.add` throws, `_stop` exits before `maybeAsk`. Discard (`toSave == null`) returns at `:696` |
| ≥3 launches | PASS | `minLaunches = 3` (`:80`, `:103`). Tested at `test:63-66`, `:160-176` |
| ≥2 days since first use | PASS | `minAge = 2 days` (`:83`, `:102`). Tested at `test:51-62`, `:148-158` |
| ≥120 days between asks | PASS | `cooldown = 120 days` (`:86`, `:105`). Tested at `test:67-76`, `:122-133` |
| ≤3 asks ever | PASS | `maxAsks = 3` (`:89`, `:104`). Tested at `test:77-80`, `:178-195` |
| Online only | PASS | `offline` blocks (`:101`). An unknown connectivity state is treated as offline (`:146-147`). Tested at `test:50`, `:200-209` |
| Eligibility persisted | PASS | `StoreKeys.reviewFirstUse/Launches/LastAsked/Asks` via `LocalStore` (shared_preferences) (`:124-134`, `:183-190`) |
| Ask recorded BEFORE calling the API | PASS | `setInt(reviewLastAsked)` + `setInt(reviewAsks)` at `:183-190` precede `requestReview()` at `:192`. Tested at `test:122-133` (records written, second ask refused) |
| Re-entrancy guard | PASS (bonus) | `_inFlight` at `:155-166`. Tested at `test:135-146` |
| Injected behind a provider | PASS | `storeReviewerProvider` (`:52-54`), `offlineProvider`, `clockProvider`, overridden in tests (`test:91-100`) |
| Unit test per rule | PASS | See the rows above |
| Settings "Rate the app" row → `openStoreListing(appStoreId: AppConstants.appStoreId)` | PASS (code) | `settings_screen.dart:213-217` → `ReviewController.openStoreListing` (`:197-198`) → `InAppReview.instance.openStoreListing(appStoreId: AppConstants.appStoreId)` (`:47-49`) |

### Must-fix before publish (not a FAIL by itself)
- **`AppConstants.appStoreId = 'ASC_APP_ID_PLACEHOLDER'`** (`lib/core/constants/app_constants.dart:12`).
  On iOS, "Rate the app" would open a broken App Store URL. Android ignores the parameter and
  uses the package name. Fill it in with the numeric ASC app id once the founder creates the ASC record,
  rebuild, and confirm `AppConstants.appStoreIdIsPlaceholder` is false. That getter exists but nothing
  enforces it at build time, so the publish stage must check it.

### Non-blocking observations
- `settings_screen.dart:216` discards the Future from `openStoreListing()`. A `PlatformException`
  (for example, no store app on a de-Googled Android) would surface as an unhandled async error, not a crash.
  A `try/catch` with a snackbar would be tidier. Low priority.
- The write-before-ask order is proven by reading the code, not by a test. A `FakeReviewer` that
  checks `reviewAsks` inside `requestReview()` would pin it. Also, no widget test asserts that saving a
  session reaches `maybeAsk`; the wiring is verified by reading the code only. Both are nice-to-haves.

---

## Founder decisions surfaced (none blocking)
1. **Price: keep £2.99** (recommended). Optional: set US $2.99 / €2.99 explicitly on Play for parity
   with Apple, instead of Play's auto-converted figures.
2. **Paid upfront vs free + £2.99 unlock:** ship paid now (it keeps every option open). Revisit at
   about 90 days using ASC Sales and Trends and Play orders. Converting Play paid→free is **irreversible** and
   needs a Play grandfathering mechanism shipped first. That needs explicit founder sign-off if it ever comes up.
3. **Cross-promotion with SolarWise** (sibling free calculator app): a "More from Froggy Eye" link
   in each app is cheap and on-brand. It's optional and post-launch.

Verdict: PASS
