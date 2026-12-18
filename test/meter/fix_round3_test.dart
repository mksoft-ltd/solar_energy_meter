// Regression tests for the stage-4a re-verification (docs/audits/code-review.md,
// "Re-verification of fix round 2"), Minor-4: the 8 s "not responding"
// timeout fired on a healthy sensor that had simply gone quiet.
//
// Android's TYPE_LIGHT reports once when it starts and then only when the
// light changes. At night (or with no fix yet, or the sensor facing away)
// no sky factor can be computed, so nothing is held, and the old timeout
// re-armed on every stale tick and declared the sensor dead. The timeout
// must only guard the wait for the FIRST reading after the stream starts.
// Seen to fail on the unfixed code first.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/settings/data/settings_controller.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';
import '../helpers/meter_rig.dart';

SensorCapabilities _iphoneWithCamera(String permission) => SensorCapabilities(
  orientation: true,
  lightSensor: false,
  camera: true,
  cameraPermission: permission,
);

/// Statuses sampled once a second for [seconds].
List<SkyStatus> _watch(Rig r, int seconds) => <SkyStatus>[
  for (int i = 0; i < seconds; i++) ...<SkyStatus>[
    (() {
      r.settle(const Duration(seconds: 1));
      return r.reading.skyStatus;
    })(),
  ],
];

void main() {
  late LocalStore store;

  setUp(() async {
    store = await freshStore();
    await store.writeJson(
      StoreKeys.settings,
      const AppSettings(onboarded: true).toJson(),
    );
  });

  group('Minor-4: a quiet sensor is not a dead sensor', () {
    test('Android at night: one lux=0 reading, then silence, never reads '
        '"not responding"', () {
      fakeAsync((FakeAsync async) {
        final DateTime night = DateTime.utc(2026, 6, 21, 23, 0);
        final Rig r = Rig(async, store, start: night);
        r.openMeter();
        r.sensors.emitBrightness(
          BrightnessSample(
            kind: BrightnessSensorKind.lightSensor,
            lux: 0,
            saturated: false,
            time: r.now(),
          ),
        );
        final List<SkyStatus> seen = _watch(r, 30);
        expect(seen, isNot(contains(SkyStatus.sensorFailed)));
        expect(seen.last, SkyStatus.waiting);
        r.dispose();
      });
    });

    test('midday control: one reading then silence holds the last value', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(async, store);
        r.openMeter();
        r.sensors.emitBrightness(luxFor(0.6, clearOnFlat(r.now()), r.now()));
        final List<SkyStatus> seen = _watch(r, 30);
        expect(seen.first, SkyStatus.sensor);
        expect(seen, isNot(contains(SkyStatus.sensorFailed)));
        expect(seen.last, SkyStatus.sensorHolding);
        r.dispose();
      });
    });

    test('a restarted stream that never answers is still caught: the wait '
        'for a first reading starts over on every (re)subscribe', () {
      fakeAsync((FakeAsync async) {
        final DateTime night = DateTime.utc(2026, 6, 21, 23, 0);
        final Rig r = Rig(async, store, start: night);
        r.openMeter();
        r.sensors.emitBrightness(
          BrightnessSample(
            kind: BrightnessSensorKind.lightSensor,
            lux: 0,
            saturated: false,
            time: r.now(),
          ),
        );
        r.settle(const Duration(seconds: 20));
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.closeMeter();
        // The sensor comes back dead this time.
        r.sensors.brightnessSilent = true;
        r.openMeter();
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.settle(MeterController.sensorTimeout + const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        r.dispose();
      });
    });

    test('a live re-subscribe (iPhone switching camera, meter still open) '
        'also starts the wait for a first reading over', () {
      fakeAsync((FakeAsync async) {
        final DateTime night = DateTime.utc(2026, 6, 21, 23, 0);
        final Rig r = Rig(
          async,
          store,
          start: night,
          sensors: FakeSensors(caps: _iphoneWithCamera('granted')),
        );
        r.openMeter();
        r.sensors.emitBrightness(
          BrightnessSample(
            kind: BrightnessSensorKind.cameraBack,
            lux: 0,
            saturated: false,
            time: r.now(),
          ),
        );
        r.settle(const Duration(seconds: 20));
        expect(r.reading.skyStatus, SkyStatus.waiting);
        // The front camera never delivers a frame.
        r.sensors.brightnessSilent = true;
        r.c
            .read(settingsProvider.notifier)
            .update((AppSettings s) => s.copyWith(panelFace: PanelFace.screen));
        r.settle();
        expect(r.sensors.cameraRequests.last, 'front');
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.settle(MeterController.sensorTimeout + const Duration(seconds: 1));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        r.dispose();
      });
    });

    test('iPhone first run: an unanswered camera prompt is "waiting", not '
        '"not responding", however long the user takes', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: _iphoneWithCamera('notDetermined'),
            // The prompt is up: native sends nothing until it is answered.
            brightnessSilent: true,
          ),
        );
        r.openMeter();
        final List<SkyStatus> seen = _watch(r, 40);
        expect(seen, everyElement(SkyStatus.waiting));
        r.dispose();
      });
    });

    test('iPhone first run: once the prompt is answered "Allow", a camera '
        'that still never delivers a frame is caught by the timeout', () {
      fakeAsync((FakeAsync async) {
        final Rig r = Rig(
          async,
          store,
          sensors: FakeSensors(
            caps: _iphoneWithCamera('notDetermined'),
            brightnessSilent: true,
          ),
        );
        r.openMeter();
        r.settle(const Duration(seconds: 15));
        expect(r.reading.skyStatus, SkyStatus.waiting);
        // The user taps Allow; the live permission now reads granted.
        r.sensors.caps = _iphoneWithCamera('granted');
        r.settle(const Duration(seconds: 2));
        expect(r.reading.skyStatus, SkyStatus.waiting);
        r.settle(MeterController.sensorTimeout + const Duration(seconds: 2));
        expect(r.reading.skyStatus, SkyStatus.sensorFailed);
        r.dispose();
      });
    });
  });
}
