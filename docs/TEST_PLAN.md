# Solar Energy Meter: Test plan

Owner: mobile-qa-architect (pipeline stage 3). Last updated 2026-12-18 (fix round).

## Latest run (2026-12-18, fix round, Flutter 3.44.4, macOS)

| Gate | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | **No issues found** |
| Unit + widget | `flutter test` | **330 passed, 0 skipped, 0 failed** |
| Formerly skipped | `flutter test --run-skipped` | **330 passed** (nothing left to run) |
| DST zone | `TZ=Europe/London flutter test` (and `--run-skipped`) | **330 passed** |
| Android build | `flutter build apk --debug` | OK (no native code touched) |

QA stage run (before the fix round): 305 passed, 13 skipped; `--run-skipped` failed 15
(the 13 below plus 2 BUG-6 knock-ons in `screens_flows_test.dart`), each re-confirmed
on the unfixed tree before fixing.
| Screenshot journey, iOS | `integration_test/capture_ios.sh <udid>` on iPhone 17 Pro Max sim (iOS 26.0) | **passed**: 6/6 captures, 1320x2868, 6 distinct md5s, flutter drive exit 0 |
| Screenshot journey, Android | not run (no emulator booted this session) | compiles; recipe below |

Every bug below was demonstrated by a failing test, skipped until fixed. All eight are
now **fixed in `476aa0f`** and their tests run un-skipped. The fix round added 12
regression tests (`test/data/fix_round_persistence_test.dart`,
`test/widgets/fix_round_regressions_test.dart`, one in `meter_controller_test.dart`),
each verified to fail on the unfixed tree.

## Bugs found by QA (all fixed)

| ID | Severity | Where | What the user sees | Test(s) | Status |
|---|---|---|---|---|---|
| BUG-1 | Medium | `lib/features/solar/domain/sky_factor.dart:68` (camera guard), `:197` (Smoother), `lib/features/sessions/data/records_controller.dart:61-66` | A NaN/Infinity camera exposure (e.g. `CMTimeGetSeconds` of an invalid time) passes the `<= 0` guards, gives lux = NaN, and poisons the smoothed sky factor for the rest of the meter session (output shows "–"). Saving a reading then makes `jsonEncode` throw after state was updated, so that reading **and every later one** is lost on restart. | `sky_factor_edges_test` (2), `persistence_test` (1) | **Fixed** `476aa0f`: non-finite samples dropped in `fromLux`/`fromCamera`, `Smoother.add` ignores them, the meter treats a non-finite raw factor as no reading; controllers encode before setting state (`LocalStore.encode`/`writeEncoded`), refuse non-finite readings/sessions, and drop non-finite curve points on write |
| BUG-2 | Low | `lib/shared/widgets/common.dart:196` `parseNum`; `lib/features/solar/domain/panel_output.dart:62-71` | `double.tryParse` accepts "NaN"/"Infinity"; NaN passes every `x < min \|\| x > max` validator (panel form, location dialog, number dialogs, calibration reference). Pasting "NaN" stores NaN and breaks saving settings/profiles. | `format_test` (1), `panel_spec_test` (1) | **Fixed** `476aa0f`: `parseNum` returns finite values only; `PanelSpec.validate` uses NaN-failing `min <= x && x <= max` checks |
| BUG-3 | Medium | `lib/features/solar/domain/energy_integrator.dart:50` | After the wall clock steps **back** during a session (manual time change, network time correction, travel), every sample is ignored until wall time catches up. A 1 h step froze the session for a full hour: 60 s at about 253 W integrated to 0.0 Wh. The saved session can also end before it starts. | `meter_controller_test` "a clock moved BACK…" | **Fixed** `476aa0f`: `monotonicClockProvider` (Stopwatch) is the integration timebase; session curve times and end time come from it, wall clock labels only |
| BUG-4 | Cosmetic | `lib/core/utils/format.dart:9-13`, `:34-35` | The unit is picked before rounding: 99.97 W shows "100.0 W", 999.7 W "1000 W", 9999 W "10.00 kW". An azimuth of 359.6° shows "360° N". | `format_test` (2) | **Fixed** `476aa0f`: `Fmt.power`/`Fmt.energy` choose the unit from the rounded value; azimuth rounds then wraps |
| BUG-5 | Low | `lib/features/sensors/presentation/sensor_providers.dart:144` | `LocationController.build` watches the whole settings object, so **every** settings write (including each tap on the meter's "Aim the back / Lay on panel" or "Phone / Saved panel" buttons) resets the status to "locating" and starts a new GPS fix (20 s timeout). That costs battery and makes the location chip flicker. | `location_controller_test` (1) | **Fixed** `476aa0f`: `LocationController.build` selects only mode, manual lat/lon/alt and onboarded |
| BUG-6 | Low (debug), possible release risk | `lib/features/settings/presentation/settings_screen.dart:360`, `calibration_screen.dart:234` | The number dialogs dispose their `TextEditingController` as soon as `showDialog` returns, while the dialog is still animating out. Debug builds throw "A TextEditingController was used after being disposed" on every Save/Cancel of air temperature, magnetic declination and the calibration reference. | `screens_flows_test` "saving a number dialog…" | **Fixed** `476aa0f`: new `NumberEntryDialog` owns and disposes its controller in `State.dispose`; used by settings and calibration |
| BUG-7 | Low | `lib/features/meter/presentation/meter_screen.dart:298` | The meter's "Clear-sky on panel / Cell temp. / Of rated" Row has no Flexible/Expanded and overflows by 5.6 px on a 320 pt iPhone SE (iOS 15) at Dynamic Type xxxLarge (×1.35). | `layout_sweep_test` meter·320·×1.35 | **Fixed** `476aa0f`: the three stats are equal `Expanded` columns with centred, wrapping labels |
| BUG-8 | Low | `lib/features/forecast/presentation/day_forecast_screen.dart:142`, `:156` | Day stepping adds or subtracts 24 h to a local midnight. In a DST zone, "Previous day" from 30 Mar skips 29 Mar and "Next day" from 25 Oct shows 25 Oct again. After that, "Today," and the now-marker are lost. | `day_forecast_dst_test` (2); run with `TZ=Europe/London` | **Fixed** `476aa0f`: `_shiftDays` does calendar-day arithmetic (`DateTime(y, m, d ± 1)`) |

Observations (fixed in `476aa0f`, with tests): a fractional panel count ("2.5") was
accepted and rounded to 3; it is now refused with "Whole panels only". One non-numeric
point in a stored session's curve dropped the whole session on load; now only that
point is dropped (`persistence_test` "a damaged session…" was updated from pinning the
old whole-session drop to pinning the new behaviour).

## Coverage map

| Area | Risk | Files | What is pinned |
|---|---|---|---|
| Sun position | Critical | `test/solar/solar_position_test.dart` | NREL SPA reference case, equinox, Earth–Sun distance, refraction, hemispheres |
| Clear sky, plane of array, panel output | Critical | `test/solar/irradiance_and_output_test.dart`, `test/panels/panel_spec_test.dart` | Air mass, beam, POA geometry; hand-derived frost and hot-cell cases; never negative power; spec validation at every boundary (0, negative, absurd, NaN); tolerant JSON |
| Daily yield | High | `test/solar/daily_yield_extremes_test.dart` | Polar day at 80°N: peak 503 W/m² and midnight 170 W/m², both **hand-derived**; polar night; Sydney midwinter (north beats south, best angle faces north, 45–65°); antimeridian; time-zone independence; trapezoid consistency; linear scaling |
| Orientation conventions | Critical | `test/solar/orientation_conventions_test.dart`, `test/solar/attitude_and_sky_test.dart` | 108 poses: Android ENU and iPhone NWU (transposed matrix) give the same plane for both faces; back = opposite of screen; true north vs magnetic declination; matrix-sense detection survives 0.5° gravity noise for tilts ≥ 5°; channel payload robustness |
| Sky factor | High | `test/solar/sky_factor_edges_test.dart` | Light-sensor saturation at 98% of max; camera floors/offset; front/rear kind; darkness threshold; clamping; gain limits; calibration round trip; smoother under clock steps |
| Meter engine | Critical | `test/meter/meter_engine_test.dart` | Plane source precedence, faces, night, no fix, declination, sensor face |
| Meter + recording controllers | Critical | `test/meter/meter_controller_test.dart` (fake_async) | Sky provenance: live, stale→holding, saturated, waiting, manual, no sensor, camera denied (not retried); location denied with and without a saved fix; night; uncalibrated compass; platform declination; **front/rear camera follows the chosen face**; sensors off when the meter closes; a session integrates P×t, **keeps recording on another tab**, excludes background time, survives a forward clock jump; stop() result |
| Location / permission | Critical | `test/sensors/location_controller_test.dart` | No prompt before onboarding; granted → fix saved; notDetermined/denied/deniedForever/serviceOff; saved fix kept; GPS timeout; corrupt saved fix; manual and manual-missing; manual wins over a late GPS fix |
| Persistence | High | `test/data/persistence_test.dart` | Settings round trip (every field); corrupt/foreign blobs fall back to defaults; profile activation rules; delete active → next → built-in fallback; damaged entries skipped; 200/500 caps |
| Formatting | Medium | `test/core/format_test.dart` | Unit boundaries, non-finite → "–", compass labels, hemispheres, durations, comma decimals |
| Review prompt | High | `test/review/review_prompter_test.dart`, `test/widgets/onboarding_and_meter_test.dart` | Policy rules; end to end: saving a session asks an established user exactly once and never asks a new user |
| Screens (widget) | High | `test/widgets/onboarding_and_meter_test.dart`, `test/widgets/screens_flows_test.dart`, `test/widgets/screens_test.dart` | Onboarding (Android + iOS text, single prompt, decline path); every meter banner and its action; night; flat-assumed; Saved-panel gating; save reading; session discard/keep/save; panel form validation, area helper, edit and delete; capture waits for stillness, refuses wobble, no-sensor and weak-compass states; History empty states, detail delete, swipe delete; day forecast stepping and polar night; calibration refusals, gain stored and reset; manual-location validation; sky manual; exact privacy/support URLs |
| Layout | Medium | `test/widgets/layout_sweep_test.dart` | All 11 routes × 320/375/393 pt × text ×1.0/×1.35 on the screenshot seed, measured with real Roboto metrics; any framework error fails |
| Screenshot journey | High | `integration_test/screenshots_test.dart` | The six shots of `store_assets/screenshot_specs.md`; each asserts its required element is fully on screen and no banner is showing |

**Not covered by any automated test:** the native code (`android/**/SensorsBridge.kt`,
`ios/Runner/SensorsPlugin.swift`), real sensor behaviour, and real camera, GPS and OS
permission dialogs. Nothing in `flutter test` runs native code (house-facts §27). That is
what the real-device checklist below is for.

## How to run

```bash
flutter analyze
flutter test                                   # whole suite (~10 s)
flutter test test/meter/meter_controller_test.dart
flutter test --run-skipped                     # see the known bugs fail
TZ=Europe/London flutter test --run-skipped test/widgets/day_forecast_dst_test.dart
```

Screenshot journey (needs `--dart-define=SCREENSHOT_MODE=true`, which is ignored in release):

```bash
# Android emulator: PNGs written by the driver to $SCREENSHOT_OUT (default build/screenshots)
SCREENSHOT_OUT=build/screenshots/android flutter drive -d <emulator-id> \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/screenshots_test.dart \
  --dart-define=SCREENSHOT_MODE=true

# iOS simulator: host-side capture (in-app capture can return the launch screen)
integration_test/capture_ios.sh <simulator-udid> [out-dir]   # sets dark mode + 9:41 status bar,
                                                              # fails on a missing shot or duplicate md5
```

Add `--dart-define=APPEARANCE=light` for the optional light set.

Harness notes: never `pumpAndSettle` with the meter open (it ticks at 4 Hz); `unmount()`
at the end of any test that opened a sensor screen; prefs writes go through
`tester.runAsync`; do not `container.read()` an unlistened sensor StreamProvider (this trips
Riverpod's disposed-Ref check, a test artefact that no app flow reproduces); emit a fresh
`RawAttitude` object per event (Riverpod de-duplicates identical instances).

## Screenshot flow

`integration_test/screenshots_test.dart` follows `store_assets/screenshot_specs.md`:
01_meter, 02_angle, 03_forecast, 04_session, 05_panels, 06_how_it_works. It uses dark
appearance and the same wiring as `main()` in screenshot mode.

Latest iOS run (2026-12-18, iPhone 17 Pro Max simulator, iOS 26.0): `capture_ios.sh` exit 0; journey test
"All tests passed" in 40 s; 6 captures at 1320x2868 with 6 distinct md5s (none is the launch
screen). Each frame was checked by eye: no banners, status bar at 9:41, dark appearance, and each
shot's required element fully in frame. Captures went to the session scratchpad and were not
committed. store-publisher should re-run the script into its own output directory. Android was
not run this session.

## Real-device checklist (about 10 minutes, outdoors, sunny or bright)

No automated test exercises the real sensors. Run this on one iPhone and one Android phone
before release, and write down anything that fails.

1. **First run (1 min).** Fresh install → three onboarding pages → Continue → allow location.
   The meter shows "Location" and an "≈ … W" figure within a few seconds. On iPhone, the
   first time the meter runs with the sensor on, the camera prompt appears. Allow it.
2. **Facing the sun (1 min).** "Aim the back" mode: point the back of the phone at the sun.
   "Off the sun" should drop below about 10° and the hint should say "Facing the sun…".
   Turn round so the back faces away from the sun: the output should fall sharply (to
   roughly 10–25%) and "Off the sun" should go above 90°. Small tilts should change the
   reading smoothly, with no jumps.
3. **Compass sanity (1 min).** With the back aimed at the sun, "Facing" should match the
   "Direction" figure in "Sun right now" to within about 15°. Cross-check with the phone's
   own Compass app. There should be no "magnetic, not true north" banner (iPhone with
   location on, or Android with a GPS fix). Hold the phone almost flat (3–10° tilt):
   "Facing" must not flip between two mirror-image directions.
4. **Shade (1 min).** Step into a building's shadow: the sky factor should fall within about
   2–4 s and the chip should still say "… live". Step back out: it should recover. On
   Android, hold the phone in front of your body in "Aim the back" mode and note how much
   the reading drops when you shade it, because the light sensor is next to the earpiece,
   facing you. On iPhone, cover the rear camera in "Aim the back" mode, then switch to
   "Lay on panel" and cover the front camera: each should drop the factor, and the camera
   in use should switch.
5. **Saturation (30 s).** Android: point the screen straight at the sun. Either the factor
   reads normally, or it shows "Sensor at its limit: treated as full sun". It must never
   show 0% or "–".
6. **Measure a real panel (2 min).** Panels → Add → "Measure with the phone". Lay the phone
   screen-up on a panel (or a sloped board), keep it still, and "Use this angle" should
   appear after about 2 s. Compare the tilt with a spirit-level app (±2°) and the direction
   with a compass (±10–15°). Repeat with the phone on the metal frame: if the direction
   changes a lot, that is expected, and the in-app advice to keep away from metal stands.
7. **Calibration (1 min).** Settings → Calibrate. In clear sun, about 45° away from the
   sun, tap "calibrate now": you should get "Calibrated (gain × …)" and a sky factor of
   about 100% under that sky. Reset calibration and check that it goes back.
8. **Session (2 min).** Start a session, then walk sun → shade → sun. Switch to the History
   tab (the REC badge shows on Meter), then lock the phone for 20 s and unlock it. Stop →
   Save with a note. In History the session should show its curve, and the locked time must
   **not** count (Duration > measured time).
9. **Permission denial (1 min, optional).** In OS settings, turn off location for the app.
   The meter should show the banner and keep working from the last fix. On iPhone, turn
   off the camera: the "Camera access is off" banner and the manual sky condition should
   appear.
