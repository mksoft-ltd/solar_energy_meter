// Brightness sensor edge cases: saturation, missing/garbage payloads,
// darkness, calibration limits, and non-finite camera exposure.

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

void main() {
  final DateTime t = DateTime.utc(2026, 6, 21, 12);

  group('Android light sensor payload', () {
    test('saturated at 98% of the sensor\'s maximum range', () {
      BrightnessSample s(double lux) =>
          BrightnessSample.fromLux(<String, Object>{'lux': lux, 'max': 40000}, t)!;
      expect(s(39200).saturated, isTrue);
      expect(s(39199).saturated, isFalse);
    });

    test('an unknown maximum (0) never reads as saturated', () {
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': 1e6, 'max': 0}, t)!
            .saturated,
        isFalse,
      );
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': 1e6}, t)!.saturated,
        isFalse,
      );
    });

    test('missing or non-numeric lux is dropped, not thrown', () {
      expect(BrightnessSample.fromLux(<String, Object>{}, t), isNull);
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': 'bright'}, t),
        isNull,
      );
    });
  });

  group('iPhone camera payload', () {
    Map<String, Object> cam({
      Object iso = 100,
      Object exposure = 1 / 1000,
      Object n = 1.8,
      String position = 'back',
      double minIso = 32,
      double minT = 1 / 100000,
      double offset = 0,
    }) => <String, Object>{
      'kind': 'camera',
      'position': position,
      'iso': iso,
      't': exposure,
      'n': n,
      'minIso': minIso,
      'minT': minT,
      'offset': offset,
    };

    test('front and back cameras are told apart (calibrated separately)', () {
      expect(
        BrightnessSample.fromCamera(cam(position: 'front'), t)!.kind,
        BrightnessSensorKind.cameraFront,
      );
      expect(
        BrightnessSample.fromCamera(cam(), t)!.kind,
        BrightnessSensorKind.cameraBack,
      );
    });

    test('zero, negative or missing exposure values are dropped', () {
      expect(BrightnessSample.fromCamera(cam(iso: 0), t), isNull);
      expect(BrightnessSample.fromCamera(cam(exposure: -1), t), isNull);
      expect(BrightnessSample.fromCamera(<String, Object>{'iso': 100}, t), isNull);
    });

    test('at both exposure floors and still over-exposed: saturated', () {
      final BrightnessSample s = BrightnessSample.fromCamera(
        cam(iso: 32, exposure: 1 / 100000, offset: 0.8),
        t,
      )!;
      expect(s.saturated, isTrue);
    });

    test('at the floors but correctly exposed: not saturated', () {
      expect(
        BrightnessSample.fromCamera(
          cam(iso: 32, exposure: 1 / 100000, offset: 0.1),
          t,
        )!.saturated,
        isFalse,
      );
    });

    test('over-exposed but with exposure range left: not saturated', () {
      expect(
        BrightnessSample.fromCamera(cam(iso: 400, offset: 2), t)!.saturated,
        isFalse,
      );
    });

    // BUG-1 (see docs/TEST_PLAN.md): the guard `iso <= 0 || t <= 0 || n <= 0`
    // is false for NaN, so a NaN exposure (CMTimeGetSeconds of an invalid
    // CMTime is NaN) passes straight through as lux = NaN.
    test(
      'a NaN exposure duration is dropped like any other invalid value',
      () {
        expect(
          BrightnessSample.fromCamera(cam(exposure: double.nan), t),
          isNull,
        );
        expect(BrightnessSample.fromCamera(cam(iso: double.nan), t), isNull);
        expect(
          BrightnessSample.fromCamera(cam(exposure: double.infinity), t),
          isNull,
        );
      },
      skip:
          'BUG-1: sky_factor.dart:68 lets NaN/Infinity exposure through '
          '(NaN fails every <= 0 check), producing lux = NaN',
    );
  });

  group('sky factor', () {
    BrightnessSample lux(double v, {bool saturated = false}) => BrightnessSample(
      kind: BrightnessSensorKind.lightSensor,
      lux: v,
      saturated: saturated,
      time: t,
    );

    test('too little clear-sky light on the sensor face: no comparison', () {
      // < 1000 lux expected (≈ 9 W/m²): night, deep twilight.
      expect(
        SkyFactorModel.factor(sample: lux(500), clearIrradianceOnSensor: 9),
        isNull,
      );
      expect(
        SkyFactorModel.factor(sample: lux(500), clearIrradianceOnSensor: 10),
        isNotNull,
      );
    });

    test('a negative reading clamps to 0, a brighter-than-clear one to 1', () {
      expect(
        SkyFactorModel.factor(sample: lux(-5), clearIrradianceOnSensor: 500),
        0,
      );
      expect(
        SkyFactorModel.factor(sample: lux(1e7), clearIrradianceOnSensor: 500),
        1,
      );
    });

    test('a saturated sensor reads full sun whatever its gain', () {
      expect(
        SkyFactorModel.factor(
          sample: lux(100, saturated: true),
          clearIrradianceOnSensor: 900,
          gain: SkyFactorModel.minGain,
        ),
        1,
      );
    });

    test('gain scales the reading before the clamp', () {
      // Expected lux at 500 W/m² = 55 000; 11 000 lux × 2 = 22 000 => 0.4.
      expect(
        SkyFactorModel.factor(
          sample: lux(11000),
          clearIrradianceOnSensor: 500,
          gain: 2,
        ),
        closeTo(0.4, 1e-12),
      );
    });
  });

  group('calibration limits', () {
    BrightnessSample lux(double v, {bool saturated = false}) => BrightnessSample(
      kind: BrightnessSensorKind.lightSensor,
      lux: v,
      saturated: saturated,
      time: t,
    );

    test('refuses a saturated reading, a dark sensor and a dim sky', () {
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(100000, saturated: true),
          clearIrradianceOnSensor: 900,
        ),
        isNull,
      );
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(0),
          clearIrradianceOnSensor: 900,
        ),
        isNull,
      );
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(500),
          clearIrradianceOnSensor: 5,
        ),
        isNull,
      );
    });

    test('refuses a gain outside ×0.05 … ×20 (a reading that far off is '
        'not a clear sky)', () {
      // Expected 99 000 lux at 900 W/m²; 4 000 lux would need ×24.75.
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(4000),
          clearIrradianceOnSensor: 900,
        ),
        isNull,
      );
      expect(
        SkyFactorModel.gainForClearSky(
          sample: lux(5000),
          clearIrradianceOnSensor: 900,
        ),
        closeTo(19.8, 1e-9),
      );
    });

    test('a reference reading above clear sky or at zero is refused', () {
      for (final double target in <double>[0, -0.1, 1.01]) {
        expect(
          SkyFactorModel.gainForFactor(
            sample: lux(50000),
            clearIrradianceOnSensor: 900,
            targetFactor: target,
          ),
          isNull,
          reason: 'target $target',
        );
      }
    });

    test('calibrated then measured under the same sky reads 100%', () {
      final BrightnessSample s = lux(41000);
      final double g = SkyFactorModel.gainForClearSky(
        sample: s,
        clearIrradianceOnSensor: 800,
      )!;
      expect(
        SkyFactorModel.factor(
          sample: s,
          clearIrradianceOnSensor: 800,
          gain: g,
        ),
        closeTo(1, 1e-12),
      );
    });
  });

  group('smoother', () {
    test('a clock step backwards holds the value instead of jumping', () {
      final Smoother s = Smoother();
      s.add(0.2, t);
      expect(s.add(0.9, t.subtract(const Duration(minutes: 5))), 0.2);
    });

    test('reset forgets the held value', () {
      final Smoother s = Smoother()..add(0.4, t);
      s.reset();
      expect(s.value, isNull);
      expect(s.add(0.7, t), 0.7);
    });

    // BUG-1 amplifier: one NaN sample poisons the smoothed sky factor for
    // the rest of the meter session (prev + (v - prev)·a stays NaN), so the
    // meter shows "–" until the screen is left and re-entered.
    test(
      'one non-finite sample does not poison the smoothed value',
      () {
        final Smoother s = Smoother()..add(0.8, t);
        s.add(double.nan, t.add(const Duration(milliseconds: 250)));
        final double v = s.add(0.8, t.add(const Duration(seconds: 1)));
        expect(v.isFinite, isTrue);
      },
      skip:
          'BUG-1: sky_factor.dart:197 Smoother.add accepts NaN and never '
          'recovers',
    );
  });
}
