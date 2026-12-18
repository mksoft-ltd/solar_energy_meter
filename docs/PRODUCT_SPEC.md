# Solar Energy Meter — Product Spec

Owner: flutter-architect (build stage). Last updated 2026-12-18.

## Summary

Solar Energy Meter estimates how much sunlight a surface receives at the spot,
angle and moment the user is standing in, and what their solar panels would
produce from it. The user points the back of the phone the way a panel would
face (or lays the phone on a panel, screen up). The app combines a solar
position + clear-sky irradiance model with the phone's orientation sensors and
a brightness reading (Android light sensor, iPhone camera exposure) and shows,
live: estimated output power (W), irradiance on the plane (W/m²), the energy
accumulated in a measuring session (Wh), and a projected clear-sky daily yield
(kWh) with the best fixed angle for the day.

**Every figure is an estimate.** A phone is not a calibrated pyranometer; the
UI, onboarding and "How the estimate works" screen say so. No copy anywhere may
claim measurement-grade accuracy.

- Package / bundle ID: `com.froggyeye.solarenergymeter` (Android + iOS)
- Paid upfront £2.99. **No IAP, no ads, no paywall.** All features for everyone.
- iPhone only (TARGETED_DEVICE_FAMILY = 1), portrait, iOS 15.0+. Android minSdk 24, target 36.
- Local-first: no accounts, no backend, no analytics/crash SDKs, no network
  calls for the core function. Network is touched only by the OS review sheet,
  "Rate the app" and the privacy/support links (all opened by the OS).

## Target users

- Homeowners comparing roof faces or garden spots before buying panels.
- Owners of portable / van / boat / balcony panels deciding where and at what
  angle to put them right now.
- Hobbyists and students curious about sun angle, irradiance and shading.
- Installers wanting a quick, rough sanity check (not a survey tool).

## Features

### MVP (built)

- **Live meter**: estimated AC output (≈ W/kW), plane irradiance, clear-sky
  irradiance on the plane, cell temperature, % of rated, sky factor bar with its
  source (sensor live / at max / holding / manual), sun elevation & direction,
  clear-sky beam (DNI) and ground (GHI) irradiance, location.
- **Plane source**: Phone (live) or Saved panel angle. Live mode has two faces:
  *Aim the back* (back of phone = panel face) or *Lay on panel* (screen up).
- **Sun alignment**: angle between the plane and the sun, with a hint
  ("tilt 10° steeper and turn 15° clockwise").
- **Measuring sessions**: start/stop; trapezoid-integrated energy, average,
  peak, power curve; save with a note or discard (with confirmation).
- **Saved readings**: one-tap snapshot of the current estimate.
- **Panel profiles**: name, rated W per panel, count (or area × efficiency
  helper), temperature coefficient, NOCT, system losses, inverter efficiency,
  optional mounting tilt/azimuth, "Measure with the phone" capture (waits for
  ~2 s of stillness). Active profile selector. A typical 400 W panel is used
  until the user creates one.
- **Day forecast**: clear-sky kWh for the frozen plane, power curve with "now"
  marker, sunrise/sunset, best fixed angle for that day and its kWh; day
  stepping.
- **Settings**: GPS or manual location (lat/lon/alt); sensor or manual sky
  condition; calibration; air temperature; ground reflectance (albedo);
  manual magnetic declination; How the estimate works; Rate the app; Support;
  Privacy policy.
- **Calibration** (optional): "calibrate in clear sun" or "match a reference
  W/m²"; per-sensor gain; reset.
- **Onboarding**: 3 pages (what it does, honesty, what it uses) ending in
  "Continue" → system location prompt.
- **In-app review prompt** (see below).
- **Screenshot mode**: `--dart-define=SCREENSHOT_MODE=true` (ignored in release
  builds) seeds 3 panel profiles, 3 sessions, 3 readings and replaces the
  sensors with steady fakes: Bristol UK, 21 Jun 2026 11:40 UTC, phone aimed
  34°/172°, sky factor 94%.

### Later

- Android camera fallback for phones without a light sensor (today: manual sky).
- Shade/horizon sweep (pan the phone around the horizon to map obstructions).
- Monthly/annual yield using climatological clear-sky indices (offline tables).
- Export sessions/readings as CSV.
- Widgets / Live Activity for a running session.
- iPad layout.

## Screen map

```
Onboarding (first launch only)
  └─ Continue → OS location prompt → Meter
Shell (bottom nav)
  ├─ Meter ── info → How the estimate works
  │     ├─ Save reading (snackbar)
  │     ├─ Day forecast
  │     ├─ Start/Stop session → Session summary sheet (Save / Discard)
  │     │                          └─ Save → in-app review check (value moment)
  │     └─ banners: location needed / compass calibration / magnetic north / camera off
  ├─ Panels ── Add/Edit panel ── Measure panel angle (capture)
  ├─ History (tabs: Sessions | Readings) ── Session detail (delete)
  └─ Settings ── Calibrate sensor
              ├─ How the estimate works
              ├─ Rate the app (store listing)
              ├─ Help and support (https://solarenergymeter.froggyeye.com)
              └─ Privacy policy
```

Routes: `/onboarding`, `/meter`, `/panels`, `/panels/edit?id=`, `/capture`,
`/history`, `/history/session/:id`, `/settings`, `/settings/calibration`,
`/how-it-works`, `/day`.

## Architecture

Flutter 3.44 / Dart 3.12, Riverpod 3 (Notifier/StreamProvider), GoRouter,
SharedPreferences (JSON). Plain immutable model classes with hand-written
`toJson`/`fromJson` (no codegen; models are small).

```
lib/
  app/             app.dart, router.dart, home_shell.dart
  core/            constants, theme (all tokens), storage, utils, screenshot/
  shared/widgets/  SensorHold, SectionCard, NoticeBanner, Stat, EstimateNote
  features/
    solar/domain/        pure maths (no Flutter): solar_position, irradiance,
                         panel_output, energy_integrator, daily_yield,
                         device_attitude, sky_factor, vec3
    sensors/             SensorSource (native channels) + LocationService
                         (geolocator), providers, sensor gating
    meter/               MeterEngine (pure), MeterController (4 Hz tick),
                         RecordingController, meter screen + widgets
    panels/ sessions/ settings/ forecast/ onboarding/ review/
```

Sensors run only while a screen that needs them is visible (`SensorHold`:
meter, capture, calibration) or a session is recording, and only in the
foreground. All theming is in `lib/core/theme/app_theme.dart`.

### Native code / plugins and why

| Need | Choice | Why |
|---|---|---|
| Orientation (tilt + compass) | Own channel. Android: `TYPE_ROTATION_VECTOR` → rotation matrix (ENU, magnetic) + heading accuracy. iOS: CoreMotion device motion in `xTrueNorthZVertical` (when location is allowed) else `xMagneticNorthZVertical` | One fused, gyro-stabilised attitude per platform; no third-party sensor plugin. Dart resolves the matrix convention from gravity, so a transposed matrix can't silently mirror readings. |
| Magnetic declination | Android `GeomagneticField` (built-in WMM). iOS: CoreMotion true-north frame. Fallback: manual setting + banner | No bundled WMM coefficients needed. |
| Brightness | Android ambient light sensor (lux, faces out of the screen). iOS: AVCaptureSession exposure metadata (ISO, shutter, aperture) of the camera facing the same way as the chosen face (rear for "Aim the back", front for "Lay on panel") | iOS has no public light-sensor API. Frames are discarded unread. The face-matched camera avoids reading a camera pressed against the panel. |
| Location | `geolocator` (coarse/low accuracy, foreground, one-off) | Mature; its background service is removed from the merged manifest; iOS built with `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (Podfile) so the binary has no `requestAlwaysAuthorization` reference. |
| Review | `in_app_review` | House reference implementation. |
| Online check (review only) | `connectivity_plus` | Same as reference. |
| Links | `url_launcher` | Privacy/support pages. |

iOS uses **CocoaPods, not SPM** (`flutter: config: enable-swift-package-manager:
false`) so the geolocator macro is a checked-in Podfile setting rather than a
build-machine environment variable.

## Estimation method and its limits

1. **Sun position** — NOAA solar position algorithm (Meeus); refraction per
   NOAA. Matches the NREL SPA reference case to 0.003° (unit-tested).
2. **Clear-sky irradiance** — Kasten & Young air mass with a pressure
   (altitude) correction; beam `DNI = I0·[(1−0.14h)·0.7^(AM^0.678) + 0.14h]`
   (Meinel/Laue, h in km); diffuse = 10% of beam; `I0 = 1361/R²`.
3. **Plane of array** — beam × cos(incidence) + isotropic sky diffuse
   `DHI·(1+cosβ)/2` + ground reflection `GHI·ρ·(1−cosβ)/2`.
4. **Sky factor** — measured brightness ÷ clear-sky light expected on the
   *sensor's own face* (clear-sky POA × 110 lm/W), clamped to [0, 1], smoothed
   (τ = 2 s). Camera: scene luminance `L = 12.5·N²/(t·S)`, converted to an
   illuminance equivalent `E = 20·L` (ISO 2720 C/K). A sensor at its ceiling is
   treated as clear sun (factor 1, flagged). A sensor facing away from any
   meaningful clear-sky light holds its last value. Optional per-sensor gain.
5. **Panel output** — `P = Wp·n·G/1000·(1+γ·(Tc−25))·(1−losses)·η_inv`,
   `Tc = Ta + (NOCT−20)/800·G` (Ta from Settings, default 20 °C).
6. **Session energy** — trapezoid rule over 4 Hz samples; gaps > 10 s (app in
   background, screen locked) contribute nothing.
7. **Daily yield** — 5-minute steps over the 24 h centred on local solar noon;
   best fixed angle by grid search (tilt 5°, azimuth 10°) on irradiation.

**Stated limits (shown in-app):** clear-sky model ±15% on real clear days;
phone sensors are uncalibrated, spectrally and angularly unlike a solar cell,
easily shaded by the user, and saturate in direct sun; compass errors near
metal (including panel frames) can be tens of degrees; the sky factor scales
beam and diffuse together (a simplification); daily forecasts assume a
cloudless day. Readings are for comparing spots/angles/times, not for system
design.

## Data model (local only, SharedPreferences JSON)

| Key | Content |
|---|---|
| `settings.v1` | onboarded, locationMode (gps/manual), manualLat/Lon/AltM, skySource (sensor/manual), manualSky, panelFace (back/screen), planeSource (live/saved), ambientC, albedo, manualDeclinationDeg, gains {sensorKind: gain}, activeProfileId |
| `profiles.v1` | [{id, name, spec {wp, n, gamma, noct, loss, inv}, orientation {tilt, azimuth}?}] |
| `sessions.v1` | ≤200 × {id, start, end, profile, rated, wh, peak, avg, secs, curve [[s, W]] (≤360 pts), note} |
| `readings.v1` | ≤500 × {id, t, w, g, k, sky, tilt, az, elev, profile, note} |
| `location.lastFix.v1` | last GPS fix {lat, lon, alt, t} (so the meter starts instantly), **coarsened to 0.01° (~1.1 km) and whole metres when stored** (`GeoFix.toJson`, SEC-1); a typed manual location is kept as typed |
| `review.*` | firstUse, launches, lastAsked, asks |

No location history is kept: only the single last fix. Sessions/readings store
no coordinates.

Backup: Android `android:allowBackup="true"` is explicit and deliberate
(profiles and history restore on a new phone inside the user's own Google
backup; not developer collection). iOS app data is in the user's own
iCloud/Finder backup as usual. The privacy policy must say so.

## Permissions

| Platform | Permission | Why (user-facing justification) |
|---|---|---|
| iOS | `NSLocationWhenInUseUsageDescription` (+ `NSLocationDefaultAccuracyReduced = true`, so the prompt defaults to "Precise: Off") | Approximate location to compute the sun's position (and let CoreMotion reference true north). Never leaves the phone; manual entry available. |
| iOS | `NSCameraUsageDescription` | Reads the camera's auto-exposure settings (ISO/shutter/aperture) to judge sky brightness. No photos/video taken, shown or saved. Asked when the meter first runs with the sensor on; denial falls back to a manual sky condition with a "Camera access is off" banner (also on later launches: the Dart side checks the permission before opening the camera, and re-checks on return from Settings). A camera that fails or never answers (8 s) also falls back to the manual condition, with its own banner. |
| iOS | (none for motion) | CoreMotion device motion needs no permission; no CMPedometer/CMMotionActivity symbols in the binary. |
| Android | `ACCESS_COARSE_LOCATION` | Sun position needs only approximate location. No fine, no background. |
| Android | `ACCESS_NETWORK_STATE` (merged from connectivity_plus) | Review prompt is only requested when online. |
| Android | `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (AndroidX, app-internal) | Library-internal signature permission. |
| Android | Light sensor, rotation vector | No permission required. |

Release APK has **no INTERNET permission**. geolocator's
`GeolocatorLocationService` (foregroundServiceType=location) is removed with
`tools:node="remove"`. `ITSAppUsesNonExemptEncryption = false`.

Privacy label expectation: **No data collected** (nothing leaves the device).

## In-app review

`lib/features/review/review_prompter.dart` (mirrors the blackout_toolkit
reference). Native `in_app_review` only, no pre-prompt, no gating. Asked only
after the user **saves a completed measuring session**; never on launch,
mid-measurement or after an error. Policy: ≥3 launches, ≥2 days since first
use, ≥120 days between asks, ≤3 asks ever, online only, ask recorded before
calling the API. Settings → "Rate the app" calls
`openStoreListing(appStoreId: AppConstants.appStoreId)`.

## Release checklist items owned here

- [x] `AppConstants.appStoreId` = `6848908797` (ASC record), pinned by
      `test/core/app_constants_test.dart`.
- [ ] `PRIVACY_POLICY.md` + GitHub Pages HTML at
      `https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html` (release stage).
- [ ] Support page `https://solarenergymeter.froggyeye.com` (website stage).
- [ ] Android upload keystore + `key.properties` (publish stage; gradle already wired).
- [ ] App icon (design stage; launcher icons are still Flutter defaults).
