// MeterController + RecordingController wired to fake sensors, a fake GPS and
// a fake clock, under fake time. These cover the paths the pure engine tests
// cannot: where the sky factor comes from (sensor / manual / no sensor /
// camera denied / stale / saturated), which camera is asked for, and what a
// measuring session does across backgrounding, tab switches and clock
// changes.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/data/recording_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/data/settings_controller.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';

/// One container, fake time, a clock that follows fake time plus [skew].
class Rig {
  Rig(
    this.async,
    this.store, {
    DateTime? start,
    FakeSensors? sensors,
    FakeLocation? location,
  }) : start = start ?? midsummerNoon,
       sensors = sensors ?? FakeSensors(),
       location = location ?? FakeLocation() {
    this.location.fix ??= bristol(this.start);
    c = ProviderContainer(
      overrides: baseOverrides(
        store: store,
        clock: now,
        sensors: this.sensors,
        location: this.location,
      ),
      retry: (int count, Object error) => null,
    );
  }

  final FakeAsync async;
  final LocalStore store;
  final DateTime start;
  final FakeSensors sensors;
  final FakeLocation location;
  late final ProviderContainer c;

  /// Wall-clock offset, to simulate the user (or NTP) changing the time.
  Duration skew = Duration.zero;

  DateTime now() => start.add(async.elapsed).add(skew);

  ProviderSubscription<MeterReading>? _meter;

  /// Opens the meter the way the Meter screen does: listen + hold sensors.
  void openMeter() {
    _meter = c.listen<MeterReading>(meterProvider, (_, _) {});
    c.read(sensorDemandProvider.notifier).acquire('meter');
    settle();
  }

  void closeMeter() {
    c.read(sensorDemandProvider.notifier).release('meter');
    _meter?.close();
    _meter = null;
    settle();
  }

  void settle([Duration d = const Duration(milliseconds: 600)]) =>
      async.elapse(d);

  MeterReading get reading => c.read(meterProvider);

  void dispose() {
    _meter?.close();
    c.dispose();
    async.flushMicrotasks();
  }
}

void main() {
  late LocalStore store;

  setUp(() async {
    store = await freshStore();
    await store.writeJson(
      StoreKeys.settings,
      const AppSettings(onboarded: true).toJson(),
    );
  });

  group('sky factor provenance', () {
    test('sensor live: the smoothed factor converges on the reading', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        r.sensors.emitBrightness(
          luxFor(0.5, clearOnFlat(r.now()), r.now()),
        );
        // Keep the sample fresh for 10 s (> 4 time constants).
        for (int i = 0; i < 40; i++) {
          r.sensors.emitBrightness(luxFor(0.5, clearOnFlat(r.now()), r.now()));
          r.settle(const Duration(milliseconds: 250));
        }
        expect(r.reading.skyStatus, SkyStatus.sensor);
        expect(r.reading.skyFactor, closeTo(0.5, 0.01));
        expect(
          r.reading.irradiance,
          closeTo(r.reading.clearPlane.total * r.reading.skyFactor, 1e-6),
        );
        r.dispose();
      });
    });

    test('a stale reading (> 3 s) holds the last smoothed value', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        for (int i = 0; i < 40; i++) {
          r.sensors.emitBrightness(luxFor(0.7, clearOnFlat(r.now()), r.now()));
          r.settle(const Duration(milliseconds: 250));
        }
        final double held = r.reading.skyFactor;
        r.settle(const Duration(seconds: 5)); // sensor goes quiet
        expect(r.reading.skyStatus, SkyStatus.sensorHolding);
        expect(r.reading.skyFactor, closeTo(held, 0.02));
        r.dispose();
      });
    });

    test('a saturated sensor reads as full sun and says so', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        for (int i = 0; i < 40; i++) {
          r.sensors.emitBrightness(
            luxFor(0.3, clearOnFlat(r.now()), r.now(), saturated: true),
          );
          r.settle(const Duration(milliseconds: 250));
        }
        expect(r.reading.skyStatus, SkyStatus.sensorSaturated);
        expect(r.reading.skyFactor, closeTo(1, 0.01));
        r.dispose();
      });
    });

    test('before the first reading: waiting, using the manual condition', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        expect(r.reading.skyStatus, SkyStatus.waiting);
        expect(r.reading.skyFactor, SkyCondition.clear.factor);
        expect(r.reading.hasLocation, isTrue);
        r.dispose();
      });
    });

    test('manual sky: the chosen condition, and the sensor is never started',
        () async {
      await store.writeJson(
        StoreKeys.settings,
        const AppSettings(
          onboarded: true,
          skySource: SkySource.manual,
          manualSky: SkyCondition.overcast,
        ).toJson(),
      );
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        r.settle(const Duration(seconds: 2));
        expect(r.reading.skyStatus, SkyStatus.manual);
        expect(r.reading.skyFactor, 0.25);
        expect(r.sensors.brightnessListens, 0);
        r.dispose();
      });
    });

    test('no brightness sensor on the phone: manual condition, flagged', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: const SensorCapabilities(
              orientation: true,
              lightSensor: false,
              camera: false,
            ),
          ),
        );
        r.openMeter();
        r.settle(const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.noSensor);
        expect(r.reading.skyFactor, SkyCondition.clear.factor);
        r.dispose();
      });
    });

    test('camera access denied: manual condition, flagged, not retried', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: const SensorCapabilities(
              orientation: true,
              lightSensor: false,
              camera: true,
              cameraPermission: 'denied',
            ),
            brightnessError: const SensorDeniedException('denied'),
          ),
        );
        r.openMeter();
        r.settle(const Duration(seconds: 10));
        expect(r.reading.skyStatus, SkyStatus.denied);
        expect(r.reading.skyFactor, SkyCondition.clear.factor);
        expect(
          r.sensors.brightnessListens,
          1,
          reason: 'a denial must not re-open the camera in a loop',
        );
        r.dispose();
      });
    });
  });

  group('degraded location and night', () {
    test('location denied with no saved fix: no estimate, nothing invented',
        () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          location: FakeLocation(state: LocationPermissionState.deniedForever),
        );
        r.openMeter();
        r.settle(const Duration(seconds: 1));
        expect(r.reading.hasLocation, isFalse);
        expect(r.reading.sun, isNull);
        expect(r.reading.output.acWatts, 0);
        expect(r.reading.alignment, isNull);
        expect(r.c.read(locationProvider).status, LocationStatus.denied);
        r.dispose();
      });
    });

    test('location denied but a fix was saved earlier: the estimate runs '
        'from it', () async {
      await store.writeJson(
        StoreKeys.lastFix,
        bristol(midsummerNoon.subtract(const Duration(days: 3))).toJson(),
      );
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          location: FakeLocation(state: LocationPermissionState.denied),
        );
        r.openMeter();
        expect(r.reading.hasLocation, isTrue);
        expect(r.reading.output.acWatts, greaterThan(100));
        final LocationInfo loc = r.c.read(locationProvider);
        expect(loc.status, LocationStatus.denied);
        expect(loc.cached, isTrue);
        r.dispose();
      });
    });

    test('at night: zero output, the sensor is held, no alignment hint', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          start: DateTime.utc(2026, 12, 21, 23),
        );
        r.openMeter();
        for (int i = 0; i < 8; i++) {
          r.sensors.emitBrightness(
            BrightnessSample(
              kind: BrightnessSensorKind.lightSensor,
              lux: 3,
              saturated: false,
              time: r.now(),
            ),
          );
          r.settle(const Duration(milliseconds: 250));
        }
        expect(r.reading.isNight, isTrue);
        expect(r.reading.output.acWatts, 0);
        expect(r.reading.irradiance, 0);
        expect(r.reading.alignment, isNull);
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.dispose();
      });
    });
  });

  group('orientation', () {
    test('an uncalibrated compass is reported for the live plane only', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        r.sensors.emitAttitude(
          androidAttitude(
            poseWithScreen(const PlaneOrientation(tiltDeg: 145, azimuthDeg: 0)),
            accuracy: CompassAccuracy.unreliable,
          ),
        );
        r.settle();
        expect(r.reading.planeOrigin, PlaneOrigin.live);
        expect(r.reading.compass, CompassAccuracy.unreliable);
        // "Aim the back": back normal = opposite of the screen.
        expect(r.reading.plane.tiltDeg, closeTo(35, 1e-6));
        expect(r.reading.plane.azimuthDeg, closeTo(180, 1e-6));
        r.dispose();
      });
    });

    test('Android declination from the platform is added to the live plane',
        () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store, sensors: FakeSensors(declinationDeg: -1.5));
        r.openMeter();
        r.sensors.emitAttitude(
          androidAttitude(
            poseWithScreen(const PlaneOrientation(tiltDeg: 145, azimuthDeg: 0)),
          ),
        );
        r.settle();
        expect(r.reading.plane.azimuthDeg, closeTo(178.5, 1e-6));
        expect(r.reading.azimuthUncorrected, isFalse);
        r.dispose();
      });
    });

    test('the camera facing the chosen face is requested (iPhone)', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: const SensorCapabilities(
              orientation: true,
              lightSensor: false,
              camera: true,
            ),
          ),
        );
        r.openMeter();
        expect(r.sensors.cameraRequests.last, 'back');
        r.c
            .read(settingsProvider.notifier)
            .update((AppSettings s) => s.copyWith(panelFace: PanelFace.screen));
        r.settle();
        expect(
          r.sensors.cameraRequests.last,
          'front',
          reason: '"Lay on panel": the rear camera is pressed against it',
        );
        r.dispose();
      });
    });

    test('closing the meter switches the sensors off', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        expect(r.c.read(sensorsOnProvider), isTrue);
        r.closeMeter();
        expect(r.c.read(sensorsOnProvider), isFalse);
        // The 4 Hz tick stops: the reading's clock no longer advances.
        // (Don't c.read() the sensor StreamProviders here: reading an
        // unlistened async* provider trips Riverpod's disposed-Ref check, a
        // test artefact that no app flow reproduces.)
        r.c.listen<MeterReading>(meterProvider, (_, _) {});
        final DateTime frozen = r.reading.time;
        r.settle(const Duration(seconds: 5));
        expect(r.reading.time, frozen);
        r.dispose();
      });
    });
  });

  group('measuring session', () {
    const PanelProfile profile = PanelProfile.fallback;

    /// Starts a session with a steady sky so power is ~constant.
    Rig recording(FakeAsync async) {
      final Rig r = Rig(async, store);
      r.openMeter();
      r.c.read(recordingProvider.notifier).start(profile);
      r.settle();
      return r;
    }

    double wh(Rig r) => r.c.read(recordingProvider)!.integrator.wattHours;
    double watts(Rig r) => r.reading.output.acWatts;

    test('a minute in the open integrates power × time', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        final double before = wh(r);
        final double p = watts(r);
        r.settle(const Duration(seconds: 60));
        // Midday power barely changes in a minute; 2% covers it.
        expect(wh(r) - before, closeTo(p / 60, p / 60 * 0.02));
        r.dispose();
      });
    });

    test('keeps recording on another tab (no screen listening to the meter)',
        () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        final double p = watts(r);
        r.closeMeter(); // user switches to History; the recorder still holds
        expect(r.c.read(sensorsOnProvider), isTrue);
        final double before = wh(r);
        r.settle(const Duration(seconds: 60));
        expect(wh(r) - before, closeTo(p / 60, p / 60 * 0.02));
        r.dispose();
      });
    });

    test('time in the background is not counted', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        r.settle(const Duration(seconds: 30));
        final double before = wh(r);
        final Duration measuredBefore =
            r.c.read(recordingProvider)!.integrator.measuredDuration;
        r.c.read(appForegroundProvider.notifier).set(false);
        r.settle(const Duration(minutes: 5));
        expect(wh(r), before, reason: 'no samples while backgrounded');
        r.c.read(appForegroundProvider.notifier).set(true);
        r.settle(const Duration(seconds: 30));
        final Duration measured =
            r.c.read(recordingProvider)!.integrator.measuredDuration;
        // ~30 s more measured, not 5.5 minutes.
        expect(
          (measured - measuredBefore).inSeconds,
          inInclusiveRange(28, 31),
        );
        r.dispose();
      });
    });

    test('stop() hands back the session and releases the sensors', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        r.closeMeter();
        r.settle(const Duration(seconds: 90));
        final MeasurementSession s = r.c.read(recordingProvider.notifier).stop()!;
        r.settle();
        expect(r.c.read(recordingProvider), isNull);
        expect(r.c.read(sensorsOnProvider), isFalse);
        expect(s.measuredSeconds, inInclusiveRange(89, 91));
        expect(s.endedAt.difference(s.startedAt).inSeconds, inInclusiveRange(90, 92));
        expect(s.curve.first.$1, greaterThanOrEqualTo(0));
        expect(s.curve.last.$1, lessThanOrEqualTo(92));
        expect(s.ratedWatts, profile.spec.ratedWattsTotal);
        expect(s.wattHours, greaterThan(0));
        expect(r.c.read(recordingProvider.notifier).stop(), isNull);
        r.dispose();
      });
    });

    test('starting twice does not reset a running session', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        r.settle(const Duration(seconds: 20));
        final DateTime started = r.c.read(recordingProvider)!.startedAt;
        r.c.read(recordingProvider.notifier).start(profile);
        expect(r.c.read(recordingProvider)!.startedAt, started);
        r.dispose();
      });
    });

    test('a clock moved FORWARD mid-session is a gap, not hours of energy', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        r.settle(const Duration(seconds: 30));
        final double before = wh(r);
        r.skew = const Duration(hours: 2);
        r.settle(const Duration(seconds: 1));
        expect(wh(r) - before, lessThan(watts(r) / 3600 * 2));
        r.dispose();
      });
    });

    // BUG-3: EnergyIntegrator.add ignores any sample earlier than the last
    // one (`if (dt.isNegative) return;`) without moving its reference point,
    // so after the wall clock steps back by X every sample is discarded for
    // X of real time. A 1-hour step (manual time change, time-zone-
    // correcting network time, travel with "set automatically" off) freezes
    // the session's energy for an hour while the meter keeps showing power,
    // and the saved session's end can precede its start.
    test(
      'a clock moved BACK mid-session keeps integrating',
      () {
        fakeAsync((FakeAsync async) {
          final Rig r = recording(async);
          r.settle(const Duration(seconds: 30));
          r.skew = const Duration(hours: -1);
          r.settle(const Duration(milliseconds: 500));
          final double before = wh(r);
          final double p = watts(r);
          r.settle(const Duration(seconds: 60));
          expect(wh(r) - before, closeTo(p / 60, p / 60 * 0.05));
          r.dispose();
        });
      },
    );

    // Fix-round regression for the second BUG-3 symptom: the saved session's
    // end and curve come from the monotonic clock, so a backward wall step
    // can neither end it before it starts nor give it negative curve times.
    test('a clock moved BACK mid-session still saves a forward session', () {
      fakeAsync((FakeAsync async) {
        final Rig r = recording(async);
        r.settle(const Duration(seconds: 30));
        r.skew = const Duration(hours: -1);
        r.settle(const Duration(seconds: 30));
        final MeasurementSession s =
            r.c.read(recordingProvider.notifier).stop()!;
        expect(s.endedAt.difference(s.startedAt).inSeconds, closeTo(60, 1));
        expect(s.measuredSeconds, closeTo(60, 1));
        expect(s.curve.every(((double, double) p) => p.$1 >= 0), isTrue);
        expect(s.curve.last.$1, closeTo(60, 1));
        r.dispose();
      });
    });
  });
}
