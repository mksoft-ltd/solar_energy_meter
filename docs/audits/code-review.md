# Code review: Solar Energy Meter

Reviewer: mobile-code-reviewer (stage 4a). Date: 2026-12-18. Reviewed at HEAD `d073bb4`, which follows the QA fix round `476aa0f`.

Scope: all Dart under `lib/`, plus the native bridges `android/app/src/main/kotlin/com/froggyeye/solarenergymeter/{MainActivity,SensorsBridge}.kt` and `ios/Runner/{AppDelegate,SceneDelegate,SensorsPlugin}.swift`. Store metadata and security are out of scope because other auditors own them.

How the claims were checked. Each Major finding below was confirmed against library source or by running code, not just by reading the app:

- I wrote a scratch probe test outside the repo. It uses the repo's own `test/helpers/fakes.dart` with the real provider graph. No repo file was changed.
- I read the Flutter SDK's `EventChannel` source and Riverpod 3.5.0's `element.dart`.
- I timed the day-forecast grid search in an AOT build.

## CODE QUALITY SCORE

**7 / 10.** The maths is clean and well documented. The pure domain layer is unit-tested. The engine is separate from the controller, and the controller is separate from the widgets.

The orientation conventions are the best part. Gravity decides between the matrix and its transpose, so a convention mistake cannot silently mirror readings. I checked the edge cases: the choice is only ambiguous when the phone is flat or face-down, and then the azimuth does not matter.

What costs points is the native-to-Dart seam: how channel errors arrive and how Riverpod 3 pauses providers. Both Major findings come from there, and neither can show up in `flutter test` with the current fakes.

## PERFORMANCE RISK LEVEL

**Medium.** The 4 Hz and 15 Hz paths are cheap. The day-forecast grid search takes 7–8 ms per run in AOT on the build Mac, which is fine.

The risk is Major-1. While the meter is not being listened to, native sensor events are buffered in Dart without limit and then replayed in a burst. While a pushed route covers the meter, the sensors (including the iPhone camera) keep running for nothing.

---

## Findings

### Major-1: A measuring session on another tab integrates a frozen plane and sky, while sensor events pile up unbounded

- **Severity:** Major
- **Location:**
  - `lib/features/meter/data/meter_controller.dart:34-47` (the only consumers of `orientationProvider` and `brightnessProvider` are `ref.listen` calls inside `meterProvider`)
  - `:53-64` (the `Timer.periodic` keeps ticking)
  - `:142-145` (`addSample`)
  - `lib/features/meter/data/recording_controller.dart:30-32` (doc: "switching tabs does not stop it")
  - `lib/app/router.dart:42-66` (plain `ShellRoute`, so switching tabs disposes `MeterScreen`)
- **Evidence:**
  - **The mechanism in Riverpod 3.5.0.** When a provider loses its last active listener, `onCancel()` deactivates its own subscriptions (`riverpod-3.5.0/lib/src/core/element.dart:1067-1071`). That makes upstream providers inactive too. An inactive `StreamProvider` then **pauses** its stream subscription (`element.dart:231-236`: `_cancelSubscription?.pause?.call()`).
  - **What that does here.** Switching tabs disposes `MeterScreen`, so `meterProvider` has no listeners. Its subscriptions to the orientation and brightness providers are deactivated, and both sensor streams are paused. The `recording` sensor holder keeps `sensorsOnProvider` true, so the native listeners keep sending events. A paused broadcast subscription buffers them.
  - **The timer still runs.** It calls `rec.addSample(now, r.output.acWatts)` with the `_attitude` from the moment of the tab switch. After 3 s the brightness sample goes stale, so the sky factor becomes the held smoother value.
  - **Probe result.** I ran a scratch test against the real providers (`FakeSensors` and `androidAttitude` from `test/helpers/fakes.dart`). It records with the back aimed 30° south, switches tab as `Rig.closeMeter()` does, then turns the phone 70° north for 10 s:

    | | plane after the turn | power |
    |---|---|---|
    | meter open (control) | 70.0° / 0.0° | 38.9 W |
    | meter closed | **30.0° / 180.0°** (frozen) | **294.5 W** |

    In the closed case the session kept integrating 294.5 W. When a listener came back, **all 40** events emitted while away were replayed at once.
  - **Why the tests pass.** The existing test "keeps recording on another tab" (`test/meter/meter_controller_test.dart:423-435`) holds power constant, so it cannot see this.
  - **The same pause on pushed routes.** `/day` and `/how-it-works` are pushed over a still-mounted `MeterScreen`. Riverpod's `Consumer` pauses its subscription when `TickerMode` is off (`flutter_riverpod-3.5.0/lib/src/core/consumer.dart:402-416`). The meter's `SensorHold` is still held, so the native sensors run and buffer, and the iPhone camera (green privacy dot) stays on while the user reads the forecast. This part is inferred from the same mechanism; the tab case is the one I ran.
- **Why it matters:**
  - Energy is the app's headline number. A session recorded while the user is on History or Panels (the spec says this is supported) is wrong in the direction of whatever pose it froze on, and nothing in the UI says so.
  - The buffered events are about 19 platform maps per second, with no limit. They grow for the length of the session and are replayed on return, which causes jank and a stale burst through `DeviceAttitude.resolve`.
- **Suggested fix (checked: the probe passes with it):**
  - Keep `meterProvider` active for the app's lifetime with a container-level listener. Container subscriptions are never paused by `TickerMode`.
  - Its subscriptions then stay active, and the sensor streams stay unpaused. Native lifecycle stays governed by `sensorsOnProvider`, as designed.
  - With `final keep = c.listen(meterProvider, (_, _) {});` added, the probe's closed-meter case reads 70.0° / 0.0° and 38.9 W, with 0 buffered events.

  ```dart
  // main.dart, after creating `container`:
  container.listen<MeterReading>(meterProvider, (_, _) {}); // app lifetime
  ```

  Then make `SensorHold` release its demand when its route is covered and no session is recording (`TickerMode.of(context)` or `RouteAware`), so `/day` and `/how-it-works` stop the camera and compass.
- **Regression test (written to bite):** Use `recording(async)`, then `closeMeter()`, then emit a *different* attitude for 10 s. Assert that `meterProvider.plane` follows it, and that the Wh added matches the new power rather than the old. The current code fails this, as the probe shows.

### Major-2: On iPhone, camera access that was already denied or restricted never reaches Dart, so the meter shows "Reading sky…" forever on assumed clear sky

- **Severity:** Major
- **Location:**
  - `ios/Runner/SensorsPlugin.swift:140-141` (`default: return FlutterError(code: "denied", …)` from `onListen`)
  - `lib/features/sensors/data/sensor_source.dart:101-108`
  - `lib/features/sensors/presentation/sensor_providers.dart:88-111`
  - `lib/features/meter/data/meter_controller.dart:45-46, 82-89`
- **Evidence:**
  - **Where the error goes.** A `FlutterError` *returned from* `onListen` becomes an error reply to the channel's `listen` call. Flutter's `EventChannel.receiveBroadcastStream` catches that and sends it to `FlutterError.reportError`, **not into the stream**. See `flutter/packages/flutter/lib/src/services/platform_channel.dart:710-721` and its doc comment: "Errors occurring during stream activation … are reported through the [FlutterError] facility."
  - **What Dart sees.** No data and no error. `_brightnessDenied` stays false, so `_sky()` returns `(manualSky, SkyStatus.waiting)` on every tick.
  - **What the user sees.** The default `manualSky` is `SkyCondition.clear` (`app_settings.dart:32`). The meter shows full clear-sky output, the chip says "Reading sky…", and the note says "Waiting for the brightness sensor". The "Camera access is off" banner and its Allow action never appear.
  - **Which paths are affected.** Only the first-run prompt path works (`requestAccess` → `self.sink?(FlutterError…)`, line 136), because there the error goes through the sink. Every later launch after a denial goes through the `default:` branch, and so does a Screen Time restriction.
  - **The fallback is never used.** `SensorCapabilities.cameraPermission` already carries `cameraAuth` from native, but nothing in `lib/` reads it.
  - **Why the tests pass.** The test "camera access denied" (`test/meter/meter_controller_test.dart:210-227`) uses a fake that *throws into the stream*, which the real channel never does for this path. The device checklist's step 9 would catch it on a second launch.
- **Why it matters:**
  - Camera denial is a normal user choice, and App Review often exercises it.
  - The app then presents an assumed-clear-sky estimate labelled as "waiting for the sensor". That contradicts the spec ("denial falls back to a manual sky condition", flagged with a banner) and the app's "estimate, honestly labelled" stance. The user has no path to recover.
- **Suggested fix (both halves):**
  - **Native.** Never return a denial from `onListen`. Deliver it through the sink and return `nil`:
    ```swift
    default:
      DispatchQueue.main.async { [weak self] in
        self?.sink?(FlutterError(code: "denied", message: "Camera access is off", details: nil))
      }
      return nil
    ```
    Apply the same rule to the orientation `unavailable` errors in `OrientationStream.onListen` (`:58-68`).
  - **Dart, belt and braces.** In `brightnessProvider`, when `caps.camera && (caps.cameraPermission == 'denied' || caps.cameraPermission == 'restricted')`, throw `SensorDeniedException` before subscribing.
  - **Regression test.** Make the fake's `brightness()` return a stream that never emits (which is what the real channel does here), with `cameraPermission: 'denied'`. Expect `SkyStatus.denied`. That test fails today.

### Minor-1: The monotonic clock on Android stops during deep sleep, so saved session durations shrink after a screen lock

- **Severity:** Minor
- **Location:**
  - `lib/core/storage/local_store.dart:77-81` (`Stopwatch`)
  - `lib/features/meter/data/recording_controller.dart:76-80` (`endedAt = startedAt + monotonic length`)
  - Shown at `session_detail_screen.dart:80-83`, `history_screen.dart:80` and `session_summary_sheet.dart:69`
- **Evidence:**
  - Dart's `Stopwatch` reads the VM's monotonic ticks. On Android that is `CLOCK_MONOTONIC`, which does not count time while the device is suspended. A locked phone suspends quickly when nothing holds a wakelock.
  - After a lock mid-session, the saved `endedAt` and the "Duration" stat under-state the real wall-clock span. The curve's x-axis closes the gap, and a lock short enough in *awake* time (10 s or less) is bridged by the trapezoid rule.
  - Energy is barely affected (at most about 10 s of average power). The live "Recording…" timer uses wall time (`meter_screen.dart:644`), so it will disagree with the saved duration.
  - On iOS the Dart VM's clock source (`CLOCK_MONOTONIC_RAW` vs `mach_absolute_time`) decides whether this applies; I could not confirm that from this machine. Device checklist step 8 ("Duration > measured time") may not show it after only a 20 s lock.
- **Suggested fix:** Keep monotonic time as the integration timebase. Add a gap rule that cross-checks the wall clock: a segment counts only if both wall Δt and monotonic Δt are between 0 and `maxGap`. For the end time, use wall-now when it is at or after the start and at least the monotonic length. Otherwise fall back to start plus monotonic length, which keeps the BUG-3 protection.

### Minor-2: The iPhone camera delivers about 30 fps just to read exposure metadata

- **Severity:** Minor (battery/thermal)
- **Location:** `ios/Runner/SensorsPlugin.swift:159-176, 180-200`
- **Evidence:** The `.low` preset still runs at the format's default frame rate. Every frame wakes the delegate on `queue` and is dropped. Only 4 per second are used (`>= 0.25` s throttle). The capture delegate also shares the serial queue that runs `startRunning()`/`stopRunning()`, so a start or stop blocks frame delivery and the reverse.
- **Suggested fix:** Inside `lockForConfiguration`, set `dev.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 10)` (and the max to match, if the format allows) so auto-exposure still converges. Give the sample-buffer delegate its own queue, separate from the session-control queue.

### Minor-3: Non-denial brightness errors also leave the meter "waiting" forever

- **Severity:** Minor
- **Location:** `sensor_source.dart:103-108` (rethrows other `PlatformException`s), `meter_controller.dart:45-46`
- **Evidence:** An iOS `"unavailable"` (no camera at the wanted position, `SensorsPlugin.swift:151-157`) becomes an `AsyncError` that is not a `SensorDeniedException`. `_sample` becomes null and `_brightnessDenied` stays false, so the status shows `waiting` indefinitely, again on the clear-sky default.
- **Suggested fix:** Map any terminal brightness error to `SkyStatus.noSensor` (manual condition, labelled), not `waiting`.

### Nit-1: The camera banner's "Allow" goes through the location controller

`meter_screen.dart:141` calls `ref.read(locationProvider.notifier).openSettings()`. This works, because it opens the app's settings page, but it couples camera UI to the location controller. Move `openSettings` to a small `appSettingsLauncher` or onto `SensorSource`.

### Nit-2: An unhandled `ArgumentError` path in `_stop`

`meter_screen.dart:697`: `sessionsProvider.add` throws `ArgumentError` for a non-persistable session, and `_stop` does not catch it, unlike `_saveReading`. It cannot happen today because the integrator sanitises watts. Catch it anyway so a future change cannot silently drop a session with no snackbar.

### Nit-3: The clear-sky model counts altitude twice

`irradiance.dart:50-69` uses the pressure-corrected air mass *and* the Laue altitude term. PVEducation's form uses plain air mass with the `0.14h` term. At 1500 m with zenith 30°, that gives about +3% DNI. This is well inside the stated ±15%, and the spec documents both terms, so it is a note only.

### Nit-4: The whole meter screen rebuilds at 4 Hz

`meter_screen.dart:32` watches the whole `MeterReading`. With this widget count it is acceptable. If profiling ever shows jank, split it with `select` per card.

---

## Items asked about that are fine

- **The DST leftover at `lib/features/solar/domain/daily_yield.dart:60` does not matter.** The window is 24 h of UTC time centred on the site's *solar* noon (`solarNoonUtc(DateTime.utc(y, m, d), lon)`), not the phone's local calendar day.
  - DST changes the phone's wall-clock labels, not the instants being integrated, and sunrise and sunset are rendered with `toLocal()` per instant.
  - The true solar day is 24 h ± about 30 s, a negligible error of under 0.05%.
  - Polar day is integrated over exactly 24 h, with both end points weighted ½ by the trapezoid rule, so nothing is double-counted.
  - No change is needed. I would remove it from any open-items list.
- **The solar maths as wired into the live meter is correct.**
  - The NOAA azimuth branch, refraction and Kasten-Young air mass are correct, and so is the Meinel/Laue DNI.
  - Plane of array: beam × cos(incidence) plus isotropic diffuse plus ground-reflected light.
  - Panel output: NOCT cell temperature and the γ, losses and inverter chain.
  - `MeterEngine.compute` applies the sky factor to the plane-of-array total and the result to `PanelOutputModel` exactly once.
  - The sky factor is computed against clear-sky light on the *sensor's own face* (`MeterEngine.sensorPlane`), which is the right comparison for the "Aim the back" mode on Android, where the light sensor faces the user.
  - I timed the grid search independently: 7–8 ms AOT. Midsummer Bristol comes out at 15° south and 2.60 kWh for a 400 W panel, which is plausible.
- **Orientation conventions are correct on both platforms.**
  - Android's gravity `(-r6, -r7, -r8)` equals Rᵀ·(0, 0, −1) for `getRotationMatrixFromVector`'s device→world matrix, and matches iOS `CMDeviceMotion.gravity` (z = −1 when flat, screen up).
  - The NWU→ENU matrix is right.
  - The "Aim the back" plane is the −screen normal and "Lay on panel" is +screen.
  - The magnetic→true rotation sign is right (true = magnetic + east declination, the same sign as Android `GeomagneticField`).
  - The transpose choice is only degenerate when R²·down = down (flat, or face-down flat), where the azimuth is meaningless.
- **Channel names match.** `com.froggyeye.solarenergymeter/{sensors,orientation,brightness}` is the same in Dart (`sensor_source.dart:70-73`), Kotlin (`SensorsBridge.kt:29-31, 166`) and Swift (`SensorsPlugin.swift:16, 23-28`). The iOS registration in `didInitializeImplicitFlutterEngine` works with the UIScene engine.
- **Native lifecycle.**
  - Android: listeners are registered on the main looper, unregistered in `onCancel` and in `cleanUpFlutterEngine`, and re-listening calls `stop*()` first. No permission is needed.
  - iOS: motion uses `stopDeviceMotionUpdates` on cancel. Camera start and stop are serialised on one queue, and `sink` is touched only on the main thread.
  - Backgrounding (`hidden`/`paused`) drops `appForegroundProvider`, which cancels both streams.
  - Permission revoked mid-session: both OSes kill the process, so there is no in-process path to handle.
  - Leaks: the instances are owned by the registrar and engine, and `AVCaptureVideoDataOutput` holds its delegate weakly.
- **Persistence ordering is right.** The order is encode → state → write (`settings_controller.dart:15-20`, `profiles_controller.dart:21-27`, `records_controller.dart:23-33, 82-92`). State changes synchronously, so rapid concurrent updates cannot lose each other. `SharedPreferences` preserves the order of writes. A failed encode leaves both state and disk unchanged. Corrupt JSON degrades per record (`fromJson` try/catch, enum fallbacks).
- **The monotonic clock change fixes BUG-3.** A wall-clock step no longer freezes or inflates integration, and `endedAt` can no longer be before `startedAt`. The remaining limitation is the sleep behaviour in Minor-1.
- **No Riverpod rebuild storms.** `MeterController` uses `ref.listen` rather than `watch`, so it is never rebuilt by the 15 Hz stream. `LocationController` watches a value-compared record, so the BUG-5 fix holds. `platformDeclinationProvider` rounds to a 0.1° cell.

---

## RECOMMENDED IMPROVEMENTS (by priority)

1. Major-1: add an app-lifetime `container.listen(meterProvider, …)`, make `SensorHold` release while its route is covered, and add a regression test that changes the attitude after the tab switch.
2. Major-2: deliver the iOS denial through the sink, not the `onListen` return. Add the Dart-side guard using `caps.cameraPermission`. Add a fake that never emits, to model the real channel.
3. Minor-3: map other terminal brightness errors to `noSensor`.
4. Minor-1: cross-check the wall clock in gap detection and `endedAt`.
5. Minor-2: cap the camera frame rate and use a separate delegate queue.
6. The nits, as convenient.

## ARCHITECTURE IMPROVEMENTS

None are structural. The domain/engine/controller split is sound. One rule is worth writing into the codebase, as a comment on `sensor_providers.dart`, so the next change does not reintroduce these bugs:

1. Under Riverpod 3, a stream that feeds a background process (here, recording) must have a listener that is never paused.
2. Native stream errors must travel through the event sink, never through the `onListen` return.

Both bugs came from fakes that behave more conveniently than the real seam. `FakeSensors` should copy the platform's behaviour: errors raised while a stream is activating do not reach the stream, and a paused stream buffers.

Native builds were not re-run in this review: no native code changed since the fix round, and this stage is read-only. Any fix to `SensorsPlugin.swift` must be followed by `flutter build ios --no-codesign` and the device checklist's steps 4 and 9 run on a second launch (house-facts §27).

Round-1 result (2026-12-18, at `d073bb4`): FAIL on Major-1 and Major-2. This is **superseded** by the re-verification below; do not act on it.

---

## Re-verification of fix round 2 (2026-12-18, at `592cb87`)

Reviewed `git diff f11d85c..592cb87`, re-reading the code rather than relying on the builder's notes. All probes and revert runs used either scratch tests outside the repo or a scratch copy of the repo. No product code or tests in this repo were changed. In the copy, `flutter analyze` is clean and `flutter test` gives **350 passed**. No tests were deleted between `f11d85c` and `592cb87`: I diffed the lists of test names.

### Major-1: CLOSED

- **The fix.** `keepMeterLive()` (`meter_controller.dart:199-200`) is a container subscription that `SolarApp` opens in `initState` and closes in `dispose` (`app.dart:20-29, 52`). Riverpod's TickerMode never pauses a container subscription.
- **My original probe, re-run against the new code with `keepMeterLive(c)` as the app does:**

  | | panel angle | power | events replayed on return |
  |---|---|---|---|
  | meter open | 70.0° / 0.0° | 38.9 W | 0 |
  | meter closed (other tab) | 70.0° / 0.0° | 38.9 W | 0 |

  Before this fix, the closed case read 30° / 180° and 294.5 W, and 40 events were replayed.
- **Background with the keep-alive.** I wrote a new probe, `probe_bg_test.dart`, with and without a recording running. Setting `appForegroundProvider` to false cancels the orientation subscription rather than pausing it: 0 events delivered while in the background, one fresh `listen` on return, and no burst. So the keep-alive does **not** hold native sensors on in the background. Their lifetime is still governed only by `sensorsOnProvider`.
- **A covered meter lets go of the sensors.** `SensorHold` (`common.dart:22-55`) now acquires and releases on `TickerMode.valuesOf(context).enabled` through `didChangeDependencies`. The widget tests show that "How it works" pushed over the meter empties the demand set and turns `sensorsOnProvider` off. With a recording running, the demand set is exactly `{recording}` and the sensors stay on, so the camera only runs when a session needs it.
- **The fake now tells "consumed live" from "replayed".** `FakeSensors.orientationDelivered` counts events at delivery, downstream of the broadcast subscription's pause buffer, so the tests' "40 delivered, 0 burst" assertions are meaningful.

### Major-2: CLOSED in Dart; the Swift side was checked by reading only

- **Dart.** `SensorCapabilities.cameraBlocked` (`sensor_source.dart:31-36`) makes `brightnessProvider` throw `SensorDeniedException` before subscribing (`sensor_providers.dart:117-119`), so the meter shows `SkyStatus.denied` and the banner. A camera that is already denied never gets a `listen` at all.
- **Resume re-read.** `app.dart:36-44` re-reads capabilities on resume only when they were blocked. iOS restarts the app when access is revoked, but not when it is granted. Invalidating capabilities rebuilds the orientation and brightness providers once: they cancel and then listen again. Native `start()` and `onListen` both stop before starting, so nothing is subscribed twice and nothing leaks.
  - For "denied at the first prompt" (capabilities still cached as `notDetermined`), backgrounding the app to visit Settings already toggles `sensorsOnProvider`, which re-subscribes on return. That path recovers too.
- **Swift, line by line (`SensorsPlugin.swift`):**
  - `sendError` (`:58-62`) posts `events(FlutterError)` with `DispatchQueue.main.async`. It is called only from `onListen`, which runs on main. Because it is async, the error arrives after the `listen` reply, when Dart's handler is already installed. `onListen` returns `nil` on all three error paths (`:68-71, :77-80, :154-156`).
  - If Dart cancels before the async block runs, the stale sink only posts a message on a channel with no handler. That is harmless.
  - Threading is correct:
    - Session start and stop run on `queue`.
    - Frames arrive on a separate `frames` queue (`:115-119, :179`), and `lastSent` is touched only there.
    - The device is read from `connection.inputPorts` (`:212-214`), so no state is shared with the session queue.
    - `sink` is still called only on main (`:136, :155, :225`).
  - The frame-rate cap is set only if one of `activeFormat.videoSupportedFrameRateRanges` contains 10 fps (`:189-197`). That avoids the Objective-C exception on formats that do not support it, and is a silent no-op on those formats. It is set after `commitConfiguration` and inside `lockForConfiguration`, after the input was added and the preset chosen, so the documented resets do not undo it.
  - The cap limits exposure to 100 ms or less, which only matters in very dim light and is irrelevant for sun metering.
  - The camera paths cannot run on the simulator. The device checklist's steps 4 and 9 (step 9 on a *second* launch) still need a real iPhone.

### Spot-check: do the regression tests bite?

I reverted each fix in a scratch copy of the repo and ran the round-2 tests:

| Fix reverted | Round-2 tests that fail (all others pass) |
|---|---|
| `keepMeterLive` made `weak: true` (does not count as an active listener) | "meter closed (other tab)…" (the "meter open" control still passes); "a session recorded on the History tab follows the phone…" |
| `cameraBlocked` check disabled | "already denied…" and "already restricted… (the real iOS behaviour)"; the widgets "banner shows… not 'Reading sky…'" and "allowing it in Settings… starts the camera" |
| `SensorHold` restored to the `f11d85c` version | "'How it works' pushed over the meter stops the sensors"; "…unless a session is recording underneath" |
| Session-clock `_offset` correction disabled | "a screen lock mid-session does not shorten the saved duration…" |

All four fixes are protected by tests that fail without them.

### Minor-1 (done differently from my suggestion): accepted

`RecordingController._sessionNow` (`recording_controller.dart:51-66`) adds `wallΔ − monoΔ` only across a gap that `MeterController.sync(false)` marks (`markGap`, `meter_controller.dart:79-84`). The gap is ignored when the wall clock went backwards or moved more than a day. I checked it against the BUG-3 protection:

- A wall-clock step while measuring never moves session time, because there is no gap pending. The old clock-step tests pass.
- A backward step across a gap is ignored.
- A *forward* manual step of less than a day made while the app is in the background inflates the saved duration by that step. The energy is unaffected, because the stretch is longer than `maxGap` and so is not counted.

That last case is an acceptable trade for the deep-sleep fix (Nit-5 below).

### Minor-2 and Minor-3: closed

- Minor-2: the camera now runs at 10 fps on its own frame queue (see the Swift review above).
- Minor-3: a non-denial stream error now gives `SkyStatus.sensorFailed`, which uses the manual condition with a banner.

### New finding introduced by this round

**Minor-4: the 8 s "not responding" timeout fires on a healthy Android light sensor that has gone quiet.**
- **Severity:** Minor
- **Location:** `meter_controller.dart:113-114, 148-154` (`_wait`)
- **Evidence:**
  - `_wait` runs whenever the sample is stale (older than 3 s) *and* nothing is held yet. Android's `TYPE_LIGHT` reports only when the value changes: it sends one event when it starts and then stays silent while the light is steady.
  - `held` stays null whenever no sky factor can be computed: when the sun is down, when there is no fix yet, or when the sensor faces away and expects less than 1000 lux.
  - My probe (`probe_night_test.dart`, Android fake, one `lux=0` reading at 23:00 UTC in Bristol, then silence) gives `waiting` for 11 s and then `sensorFailed` for good. The meter then shows "The brightness sensor is not responding…", which is false.
  - The midday control (one reading, then silence) correctly goes from `sensor` to `sensorHolding`.
- **Impact:** a false warning banner at night or before the first fix. The numbers are not affected (output is 0 at night). Separately, on the iPhone's first run, a camera permission prompt left unanswered for more than 8 s shows `sensorFailed` briefly; the first frame after "Allow" clears it.
- **Fix:** start the timeout only if *no* event has arrived since the brightness stream (re)subscribed. Once any sample has arrived, a quiet sensor is `waiting` or `sensorHolding`, never `sensorFailed`. Add the night probe above as the regression test.

**Nit-5:** a forward wall-clock step made while the app is in the background inflates the saved session duration by up to a day, as described under Minor-1. The energy is correct.

### Outside my original scope: checked for regressions only

- The saved last fix is coarsened to 0.01° in `GeoFix.toJson`. The declination cell is 0.1°, so this causes no churn.
- `NSLocationDefaultAccuracyReduced` still yields `authorizedWhenInUse`, so CoreMotion's true-north frame is unaffected.
- `allowBackup="true"` is set explicitly.
- `appStoreId = '6848908797'`.
- The Rate-the-app error snackbar, and the `ArgumentError` path in `_stop` (closes Nit-2).

I found no regressions in these. Security and store correctness are for the other auditors.

### Round-2 summary

- No Critical or Major findings remain. Major-1, Major-2, Minor-1, Minor-2, Minor-3 and Nit-2 are closed.
- Open, not blocking: Minor-4 (false "not responding" banner from a quiet Android light sensor), Nit-1, Nit-3, Nit-4 and Nit-5.
- Still owed before release (§27): `flutter build ios --no-codesign` on this commit, and the iPhone device checklist's steps 4 and 9, with step 9 on a second launch after denying the camera.

### Fix round 3 (builder, 2026-12-18): Minor-4 resolved, Nit-5 left open

- **Minor-4:** fixed in `meter_controller.dart`.
  - The timeout now applies only until the first reading arrives after the stream (re)subscribes (`_answered`). It is reset when the stream rebuilds (`isLoading`) or goes to null.
  - While the cached capabilities say the camera prompt is `notDetermined`, the live permission is re-read once a second, and the timeout starts only after the prompt is answered.
  - Your night probe is ported as `test/meter/fix_round3_test.dart`, with 6 tests: night, midday control, restart after sensors-off, live camera-switch restart, pending prompt, and prompt answered but the camera silent.
  - On the unfixed code the night test fails with `sensorFailed`. Each of the 3 parts of the fix fails its own tests when reverted.
  - `flutter analyze` is clean; `flutter test` gives 356 passed, 0 skipped.
- **Nit-5:** not fixed. Telling a forward wall-clock step made in the background apart from deep sleep needs a clock that counts suspend time (Android `elapsedRealtime`, iOS `mach_continuous_time`). That would be a native change. The only Dart options would weaken either the BUG-3 protection or the deep-sleep duration fix.

Verdict: PASS
