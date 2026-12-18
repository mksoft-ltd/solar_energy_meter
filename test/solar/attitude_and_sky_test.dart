// Phone attitude -> panel plane, and the sensor "sky factor".

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';
import 'package:solar_energy_meter/features/solar/domain/vec3.dart';

/// Device->world matrix from the world images of the device x, y, z axes.
Mat3 fromAxes(Vec3 x, Vec3 y, Vec3 z) =>
    Mat3(<double>[x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z]);

Map<String, Object> event(
  Mat3 m, {
  String frame = 'ENU',
  String north = 'magnetic',
  int accuracy = 3,
}) {
  // Gravity in device coordinates = M^T * down (M maps device -> world).
  final Vec3 g = m.transpose().apply(Vec3.down);
  return <String, Object>{
    'm': m.m,
    'g': <double>[g.x, g.y, g.z],
    'frame': frame,
    'north': north,
    'accuracy': accuracy,
  };
}

void main() {
  group('DeviceAttitude', () {
    const Vec3 e = Vec3(1, 0, 0);
    const Vec3 n = Vec3(0, 1, 0);
    const Vec3 u = Vec3(0, 0, 1);

    test(
      'phone flat, screen up: screen face is horizontal, back faces the ground',
      () {
        final DeviceAttitude a = DeviceAttitude.resolve(
          RawAttitude.fromChannel(event(Mat3.identity))!,
        );
        expect(a.plane(PanelFace.screen).tiltDeg, closeTo(0, 1e-9));
        expect(a.plane(PanelFace.back).tiltDeg, closeTo(180, 1e-9));
      },
    );

    test(
      'phone upright with the screen facing south (Android ENU convention)',
      () {
        // x -> east, y (top) -> up, z (screen) -> south.
        final Mat3 m = fromAxes(e, u, -n);
        final DeviceAttitude a = DeviceAttitude.resolve(
          RawAttitude.fromChannel(event(m))!,
        );
        final PlaneOrientation screen = a.plane(PanelFace.screen);
        expect(screen.tiltDeg, closeTo(90, 1e-9));
        expect(screen.azimuthDeg, closeTo(180, 1e-9));
        final PlaneOrientation back = a.plane(PanelFace.back);
        expect(back.tiltDeg, closeTo(90, 1e-9));
        expect(back.azimuthDeg, closeTo(0, 1e-9));
      },
    );

    test(
      'iOS NWU frame gives the same answer whichever way round the matrix is sent',
      () {
        // Same pose expressed in North-West-Up: east = -W, south = -N.
        const Vec3 nN = Vec3(1, 0, 0);
        const Vec3 nW = Vec3(0, 1, 0);
        const Vec3 nU = Vec3(0, 0, 1);
        final Mat3 deviceToNwu = fromAxes(-nW, nU, -nN);
        final Vec3 g = deviceToNwu.transpose().apply(Vec3.down);
        for (final Mat3 sent in <Mat3>[deviceToNwu, deviceToNwu.transpose()]) {
          final RawAttitude raw = RawAttitude.fromChannel(<String, Object>{
            'm': sent.m,
            'g': <double>[g.x, g.y, g.z],
            'frame': 'NWU',
            'north': 'true',
            'accuracy': 2,
          })!;
          final PlaneOrientation screen = DeviceAttitude.resolve(
            raw,
          ).plane(PanelFace.screen, declinationDeg: 30);
          expect(screen.tiltDeg, closeTo(90, 1e-9));
          expect(
            screen.azimuthDeg,
            closeTo(180, 1e-9),
            reason: 'true north: declination must not be applied',
          );
        }
      },
    );

    test('magnetic azimuth is corrected by the declination', () {
      final Mat3 m = fromAxes(e, u, -n);
      final DeviceAttitude a = DeviceAttitude.resolve(
        RawAttitude.fromChannel(event(m))!,
      );
      expect(
        a.plane(PanelFace.screen, declinationDeg: -2).azimuthDeg,
        closeTo(178, 1e-9),
      );
      expect(
        a.plane(PanelFace.screen, declinationDeg: 5).azimuthDeg,
        closeTo(185, 1e-9),
      );
    });

    test('phone lying on a 30° roof facing west reads tilt 30, azimuth 270', () {
      // Screen normal tilted 30° from up towards west; top of the phone up the slope.
      final Vec3 z = const PlaneOrientation(
        tiltDeg: 30,
        azimuthDeg: 270,
      ).normal;
      final Vec3 y = const PlaneOrientation(
        tiltDeg: 120,
        azimuthDeg: 270,
      ).normal; // up-slope, in-plane
      final Vec3 x = Vec3(
        y.y * z.z - y.z * z.y,
        y.z * z.x - y.x * z.z,
        y.x * z.y - y.y * z.x,
      );
      final DeviceAttitude a = DeviceAttitude.resolve(
        RawAttitude.fromChannel(event(fromAxes(x, -y, z)))!,
      );
      final PlaneOrientation p = a.plane(PanelFace.screen);
      expect(p.tiltDeg, closeTo(30, 1e-6));
      expect(p.azimuthDeg, closeTo(270, 1e-6));
    });

    test('toTrueEnu rotates magnetic north clockwise by the declination', () {
      final DeviceAttitude a = DeviceAttitude.resolve(
        RawAttitude.fromChannel(event(Mat3.identity))!,
      );
      final Vec3 v = a.toTrueEnu(const Vec3(0, 1, 0), declinationDeg: 90);
      expect(v.x, closeTo(1, 1e-9));
      expect(v.y, closeTo(0, 1e-9));
    });

    test('malformed channel events are rejected', () {
      expect(RawAttitude.fromChannel(null), isNull);
      expect(
        RawAttitude.fromChannel(<String, Object>{
          'm': <double>[1, 2],
        }),
        isNull,
      );
    });

    test('sun alignment: offset and suggested moves', () {
      final SunAlignment s = SunAlignment.compute(
        const PlaneOrientation(tiltDeg: 30, azimuthDeg: 170),
        sunZenithDeg: 40,
        sunAzimuthDeg: 190,
      );
      expect(s.tiltChangeDeg, closeTo(10, 1e-9));
      expect(s.turnDeg, closeTo(20, 1e-9));
      expect(s.offsetDeg, greaterThan(10));
      expect(
        SunAlignment.compute(
          const PlaneOrientation(tiltDeg: 40, azimuthDeg: 190),
          sunZenithDeg: 40,
          sunAzimuthDeg: 190,
        ).offsetDeg,
        closeTo(0, 1e-6),
      );
    });

    test('compass points', () {
      expect(compassPoint(0), 'N');
      expect(compassPoint(359), 'N');
      expect(compassPoint(180), 'S');
      expect(compassPoint(247.5), 'WSW');
    });
  });

  group('Brightness and sky factor', () {
    final DateTime now = DateTime.utc(2026, 6, 21, 12);

    test('sunny-16 exposure (ISO 100, 1/125 s, f/16) is ~80 klux, EV ~15', () {
      const double t = 1 / 125;
      expect(
        CameraExposure.ev100(iso: 100, exposureS: t, fNumber: 16),
        closeTo(14.966, 0.001),
      );
      expect(
        CameraExposure.luminance(iso: 100, exposureS: t, fNumber: 16),
        closeTo(4000, 1e-6),
      );
      expect(
        CameraExposure.illuminanceEquivalent(
          iso: 100,
          exposureS: t,
          fNumber: 16,
        ),
        closeTo(80000, 1e-6),
      );
    });

    test(
      'camera at both exposure floors and still over target is saturated',
      () {
        final BrightnessSample s = BrightnessSample.fromCamera(<String, Object>{
          'position': 'back',
          'iso': 32,
          't': 1 / 50000,
          'n': 1.8,
          'minIso': 32,
          'minT': 1 / 50000,
          'offset': 1.2,
        }, now)!;
        expect(s.saturated, isTrue);
        expect(s.kind, BrightnessSensorKind.cameraBack);
        final BrightnessSample ok =
            BrightnessSample.fromCamera(<String, Object>{
              'position': 'front',
              'iso': 50,
              't': 1 / 2000,
              'n': 2.2,
              'minIso': 32,
              'minT': 1 / 50000,
              'offset': 0,
            }, now)!;
        expect(ok.saturated, isFalse);
        expect(ok.kind, BrightnessSensorKind.cameraFront);
      },
    );

    test('light sensor saturates at its maximum range', () {
      expect(
        BrightnessSample.fromLux(<String, Object>{
          'lux': 40000,
          'max': 40000,
        }, now)!.saturated,
        isTrue,
      );
      expect(
        BrightnessSample.fromLux(<String, Object>{
          'lux': 20000,
          'max': 40000,
        }, now)!.saturated,
        isFalse,
      );
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': 'x'}, now),
        isNull,
      );
    });

    BrightnessSample lux(double v, {bool saturated = false}) =>
        BrightnessSample(
          kind: BrightnessSensorKind.lightSensor,
          lux: v,
          saturated: saturated,
          time: now,
        );

    test(
      'factor is measured / expected clear-sky light, clamped to [0, 1]',
      () {
        expect(
          SkyFactorModel.factor(
            sample: lux(55000),
            clearIrradianceOnSensor: 500,
          ),
          closeTo(1, 1e-9),
        );
        expect(
          SkyFactorModel.factor(
            sample: lux(27500),
            clearIrradianceOnSensor: 500,
          ),
          closeTo(0.5, 1e-9),
        );
        expect(
          SkyFactorModel.factor(
            sample: lux(90000),
            clearIrradianceOnSensor: 500,
          ),
          1,
        );
        expect(
          SkyFactorModel.factor(
            sample: lux(27500),
            clearIrradianceOnSensor: 500,
            gain: 1.5,
          ),
          closeTo(0.75, 1e-9),
        );
      },
    );

    test(
      'a saturated sensor reads as clear sun; too little expected light gives no factor',
      () {
        expect(
          SkyFactorModel.factor(
            sample: lux(10000, saturated: true),
            clearIrradianceOnSensor: 800,
          ),
          1,
        );
        expect(
          SkyFactorModel.factor(sample: lux(5), clearIrradianceOnSensor: 2),
          isNull,
        );
      },
    );

    test('calibration gains', () {
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(22000),
          clearIrradianceOnSensor: 500,
        ),
        closeTo(2.5, 1e-9),
      );
      expect(
        SkyFactorModel.gainForFactor(
          sample: lux(11000),
          clearIrradianceOnSensor: 500,
          targetFactor: 0.4,
        ),
        closeTo(2.0, 1e-9),
      );
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(22000, saturated: true),
          clearIrradianceOnSensor: 500,
        ),
        isNull,
      );
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(1),
          clearIrradianceOnSensor: 500,
        ),
        isNull,
        reason: 'gain far outside the plausible range',
      );
    });

    test('smoother converges with the time constant', () {
      final Smoother s = Smoother(tau: const Duration(seconds: 1));
      s.add(0, now);
      final double v = s.add(1, now.add(const Duration(seconds: 1)));
      expect(v, closeTo(0.632, 0.001));
    });
  });
}
