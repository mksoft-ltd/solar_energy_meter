// Regression tests for the stage-4 code review (docs/audits/code-review.md):
// Major-1 (a session on another tab integrated a frozen attitude while
// sensor events buffered), Major-2 / Minor-3 (a brightness stream that never
// answers, or fails, left the meter "waiting" on an assumed clear sky) and
// Minor-1 (session duration shrank when Android's monotonic clock stopped in
// deep sleep). Each was seen to fail on the unfixed code first.

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/data/recording_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';
import '../helpers/meter_rig.dart';

const SensorCapabilities _iphone = SensorCapabilities(
  orientation: true,
  lightSensor: false,
  camera: true,
);

SensorCapabilities _iphoneWithCamera(String permission) => SensorCapabilities(
  orientation: true,
  lightSensor: false,
  camera: true,
  cameraPermission: permission,
);

void main() {
  late LocalStore store;

  setUp(() async {
    store = await freshStore();
    await store.writeJson(
      StoreKeys.settings,
      const AppSettings(onboarded: true).toJson(),
    );
  });

  // Back of the phone aimed 30° up-tilt, due south (near the sun at noon).
  RawAttitude south() => androidAttitude(
    poseWithScreen(const PlaneOrientation(tiltDeg: 150, azimuthDeg: 0)),
  );
  // Back aimed steeply north, away from the sun.
  RawAttitude north() => androidAttitude(
    poseWithScreen(const PlaneOrientation(tiltDeg: 110, azimuthDeg: 180)),
  );

  group('Major-1: a session on another tab follows the live phone', () {
    for (final bool closeMeter in <bool>[false, true]) {
      test('meter ${closeMeter ? 'closed (other tab)' : 'open (control)'}: '
          'the plane and power follow an attitude change made after the '
          'switch, and events are consumed live, not replayed', () {
        fakeAsync((FakeAsync async) {
          final Rig r = Rig(async, store);
          r.openMeter();
          r.sensors.emitAttitude(south());
          r.settle(const Duration(seconds: 1));
          r.c.read(recordingProvider.notifier).start(PanelProfile.fallback);
          r.settle(const Duration(seconds: 2));
          final double southWatts = r.reading.output.acWatts;
          expect(r.reading.plane.tiltDeg, closeTo(30, 0.5));

          if (closeMeter) r.closeMeter(); // what switching tab does
          expect(
            r.c.read(sensorsOnProvider),
            isTrue,
            reason: 'the recorder holds the sensors',
          );

          // Turn the phone AFTER the switch, for 10 s at 4 Hz.
          final int deliveredBefore = r.sensors.orientationDelivered;
          double? wh0;
          for (int i = 0; i < 40; i++) {
            r.sensors.emitAttitude(north());
            r.settle(const Duration(milliseconds: 250));
            if (i == 3) wh0 = r.c.read(recordingProvider)!.integrator.wattHours;
          }
          final double wh1 = r.c.read(recordingProvider)!.integrator.wattHours;
          final double northWatts = r.reading.output.acWatts;
          expect(r.reading.plane.tiltDeg, closeTo(70, 0.5));
          expect(
            (r.reading.plane.azimuthDeg % 360).clamp(0, 360),
            anyOf(closeTo(0, 0.5), closeTo(360, 0.5)),
          );
          expect(northWatts, lessThan(southWatts * 0.5));
          // Consumed as they came, not left in a paused buffer.
          expect(r.sensors.orientationDelivered - deliveredBefore, 40);

          // The last 9 s were integrated at the NEW power.
          final double expected = northWatts * 9 / 3600;
          expect(wh1 - wh0!, closeTo(expected, expected * 0.05));

          // Coming back to the meter replays nothing.
          int burst = 0;
          final ProviderSubscription<Object?> counter = r.c.listen(
            orientationProvider,
            (_, _) => burst++,
          );
          async.flushMicrotasks();
          expect(burst, 0, reason: 'no buffered events replayed on return');
          counter.close();
          r.dispose();
        });
      });
    }
  });

  group('Major-2 / Minor-3: the sky never "waits" for ever', () {
    for (final String permission in <String>['denied', 'restricted']) {
      test('camera access already $permission and a channel that never '
          'emits (the real iOS behaviour): manual sky, flagged as denied, '
          'camera never opened', () {
        fakeAsync((FakeAsync async) {
          final Rig r = Rig(
            async,
            store,
            sensors: FakeSensors(
              caps: _iphoneWithCamera(permission),
              brightnessSilent: true,
            ),
          );
          r.openMeter();
          r.settle(const Duration(seconds: 2));
          expect(r.reading.skyStatus, SkyStatus.denied);
          expect(r.reading.skyFactor, SkyCondition.clear.factor);
          expect(r.sensors.brightnessListens, 0);
          r.dispose();
        });
      });
    }

    test('a brightness stream that never emits falls back to the manual '
        'sky, labelled, after a timeout', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: _iphoneWithCamera('granted'),
            brightnessSilent: true,
          ),
        );
        r.openMeter();
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.settle(MeterController.sensorTimeout + const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        expect(r.reading.skyFactor, SkyCondition.clear.factor);
        r.dispose();
      });
    });

    test('a late first reading still takes over from the fallback', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        r.settle(MeterController.sensorTimeout + const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        for (int i = 0; i < 8; i++) {
          r.sensors.emitBrightness(luxFor(0.6, clearOnFlat(r.now()), r.now()));
          r.settle(const Duration(milliseconds: 250));
        }
        expect(r.reading.skyStatus, SkyStatus.sensor);
        r.dispose();
      });
    });

    test('a non-denial channel error ("unavailable") falls back at once, '
        'labelled, and is not retried', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: _iphone,
            brightnessError: PlatformException(
              code: 'unavailable',
              message: 'No camera',
            ),
          ),
        );
        r.openMeter();
        r.settle(const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        expect(r.reading.skyFactor, SkyCondition.clear.factor);
        r.settle(const Duration(seconds: 10));
        expect(r.sensors.brightnessListens, 1);
        r.dispose();
      });
    });
  });

  group('Minor-1: deep sleep stops Android\'s monotonic clock', () {
    test('a screen lock mid-session does not shorten the saved duration '
        'or add a bridged segment', () {
      fakeAsync((FakeAsync async) {
        // Monotonic time = fake time minus whatever "slept".
        Duration slept = Duration.zero;
        final Rig r = Rig(async, store, monotonic: () => async.elapsed - slept);
        r.openMeter();
        r.c.read(recordingProvider.notifier).start(PanelProfile.fallback);
        r.settle(const Duration(seconds: 30));

        // Lock the phone for 5 minutes; the device is awake for only 3 s
        // of it, so CLOCK_MONOTONIC advances 3 s.
        r.c.read(appForegroundProvider.notifier).set(false);
        r.settle(const Duration(minutes: 5));
        slept = const Duration(minutes: 5) - const Duration(seconds: 3);
        r.c.read(appForegroundProvider.notifier).set(true);
        r.settle(const Duration(seconds: 30));

        final MeasurementSession s = r.c
            .read(recordingProvider.notifier)
            .stop()!;
        final int wallSeconds = s.endedAt.difference(s.startedAt).inSeconds;
        expect(
          wallSeconds,
          inInclusiveRange(359, 362),
          reason: 'the session lasted 6 min of real time',
        );
        expect(
          s.measuredSeconds,
          inInclusiveRange(58, 61),
          reason: 'only the ~60 s actually measured count',
        );
        r.dispose();
      });
    });
  });
}
