// Day forecast at the edges of the map: polar day and night, the southern
// hemisphere, the antimeridian, and the phone's time zone.
//
// The polar-day numbers are derived by hand from the model in
// docs/PRODUCT_SPEC.md (Kasten-Young air mass, Meinel/Laue beam, 10%
// diffuse), not recorded from the code:
//   80°N on 21 June, declination +23.44°:
//     noon elevation     = 90 - 80 + 23.44 = 33.44° -> z = 56.56°
//       AM = 1/(cos z + 0.50572 (96.07995 - z)^-1.6364) = 1.810
//       I0 = 1361 / 1.0163² = 1317.7 W/m² (aphelion side of the year)
//       DNI = I0 · 0.7^(AM^0.678) = 1317.7 · 0.5866 = 773 W/m²
//       GHI = DNI cos z + 0.1 DNI = 426 + 77 = 503 W/m²
//     midnight elevation = 23.44 - 10 = 13.44° (+0.07° refraction)
//       AM = 4.23, DNI = 1317.7 · 0.3874 = 510 W/m²
//       GHI = 510 · sin(13.51°) + 51 = 170 W/m²

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/daily_yield.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';

void main() {
  const PanelSpec kWp = PanelSpec(
    ratedWattsPerPanel: 1000,
    systemLossesPct: 0,
    inverterEfficiencyPct: 100,
  );
  const PlaneOrientation flat = PlaneOrientation(tiltDeg: 0, azimuthDeg: 180);

  group('polar day (80°N, 21 June)', () {
    final DailyYield y = DailyYieldCalculator.forPlane(
      day: DateTime.utc(2026, 6, 21),
      latitudeDeg: 80,
      longitudeDeg: 15,
      plane: flat,
      spec: kWp,
    );

    test('the sun never sets: sunrise and sunset are the window ends', () {
      expect(y.sunrise, y.curve.first.timeUtc);
      expect(y.sunset, y.curve.last.timeUtc);
      expect(
        y.curve.every((YieldPoint p) => p.irradiance > 0),
        isTrue,
        reason: 'there is light at every 5-minute step',
      );
    });

    test('noon peak matches the hand-derived 503 W/m² on the ground', () {
      final double peak = y.curve
          .map((YieldPoint p) => p.irradiance)
          .reduce((double a, double b) => a > b ? a : b);
      expect(peak, closeTo(503, 6));
    });

    test('midnight sun still gives the hand-derived 170 W/m²', () {
      final double low = y.curve
          .map((YieldPoint p) => p.irradiance)
          .reduce((double a, double b) => a < b ? a : b);
      expect(low, closeTo(170, 8));
    });

    test('the window is exactly 24 hours of 5-minute steps', () {
      expect(y.curve, hasLength(24 * 12 + 1));
      expect(
        y.curve.last.timeUtc.difference(y.curve.first.timeUtc),
        const Duration(hours: 24),
      );
    });

    test('the day total lies between 24 h at the midnight and noon levels', () {
      // Daily irradiation on the ground must lie between 24 h at the
      // midnight value and 24 h at the noon value.
      final double kWhPerKWp = y.kWh;
      expect(kWhPerKWp, greaterThan(24 * 0.170 * 0.9));
      expect(kWhPerKWp, lessThan(24 * 0.503));
    });
  });

  group('polar night', () {
    test('80°S in June: nothing, and the best angle is reported as flat', () {
      final DailyYield y = DailyYieldCalculator.forPlane(
        day: DateTime.utc(2026, 6, 21),
        latitudeDeg: -80,
        longitudeDeg: 0,
        plane: const PlaneOrientation(tiltDeg: 60, azimuthDeg: 0),
        spec: kWp,
      );
      expect(y.kWh, 0);
      expect(y.sunrise, isNull);
      expect(y.sunset, isNull);
      expect(y.peakWatts, 0);
      final BestOrientation best = DailyYieldCalculator.bestForDay(
        day: DateTime.utc(2026, 6, 21),
        latitudeDeg: -80,
        longitudeDeg: 0,
      );
      expect(best.kWhPerM2, 0);
      expect(best.plane.tiltDeg, 0);
    });
  });

  group('southern hemisphere (Sydney, midwinter)', () {
    double kwh(double az) => DailyYieldCalculator.forPlane(
      day: DateTime.utc(2026, 6, 21),
      latitudeDeg: -33.87,
      longitudeDeg: 151.21,
      plane: PlaneOrientation(tiltDeg: 35, azimuthDeg: az),
      spec: kWp,
    ).kWh;

    test('a north-facing roof beats a south-facing one by a wide margin', () {
      expect(kwh(0), greaterThan(kwh(180) * 2));
    });

    test('east and west roofs are near mirror images', () {
      expect(kwh(90), closeTo(kwh(270), kwh(90) * 0.03));
    });

    test('best fixed angle faces north and steep (winter sun is low)', () {
      // Noon elevation = 90 - 33.87 - 23.44 = 32.7°, so the beam-optimal
      // tilt is ~57°; diffuse pulls it a little flatter.
      final BestOrientation b = DailyYieldCalculator.bestForDay(
        day: DateTime.utc(2026, 6, 21),
        latitudeDeg: -33.87,
        longitudeDeg: 151.21,
      );
      expect(b.plane.azimuthDeg, 0);
      expect(b.plane.tiltDeg, inInclusiveRange(45, 65));
    });
  });

  group('the day is the site\'s local solar day', () {
    test('either side of the antimeridian gives the same calendar day', () {
      // Fiji-ish latitude. lon +179.9 is ~UTC+12 and lon -179.9 is ~UTC-12:
      // both windows are "21 March" locally, almost 24 h apart in UTC.
      double kwh(double lon) => DailyYieldCalculator.forPlane(
        day: DateTime.utc(2026, 3, 21),
        latitudeDeg: -17,
        longitudeDeg: lon,
        plane: flat,
        spec: kWp,
      ).kWh;
      expect(kwh(-179.9), closeTo(kwh(179.9), kwh(179.9) * 0.01));
    });

    test('solar noon sits mid-window at a far-east longitude', () {
      final DailyYield y = DailyYieldCalculator.forPlane(
        day: DateTime.utc(2026, 3, 21),
        latitudeDeg: -17,
        longitudeDeg: 178,
        plane: flat,
        spec: kWp,
      );
      final YieldPoint peak = y.curve.reduce(
        (YieldPoint a, YieldPoint b) => a.watts >= b.watts ? a : b,
      );
      // Solar noon at 178°E is ~00:05 UTC on 21 March (12:00 - 11h52m,
      // plus ~7 min equation of time).
      expect(peak.timeUtc.day, 21);
      expect(peak.timeUtc.hour * 60 + peak.timeUtc.minute, inInclusiveRange(0, 15));
    });

    test('a local-midnight DateTime and a UTC one for the same date agree', () {
      double kwh(DateTime d) => DailyYieldCalculator.forPlane(
        day: d,
        latitudeDeg: 51.45,
        longitudeDeg: -2.59,
        plane: const PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
        spec: kWp,
      ).kWh;
      expect(kwh(DateTime(2026, 6, 21)), kwh(DateTime.utc(2026, 6, 21)));
    });
  });

  group('integration', () {
    test('trapezoid over the curve equals the reported kWh', () {
      final DailyYield y = DailyYieldCalculator.forPlane(
        day: DateTime.utc(2026, 4, 1),
        latitudeDeg: 51.45,
        longitudeDeg: -2.59,
        plane: const PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
        spec: kWp,
      );
      double wh = 0;
      for (int i = 1; i < y.curve.length; i++) {
        wh += (y.curve[i].watts + y.curve[i - 1].watts) / 2 * (5 / 60);
      }
      expect(y.kWh, closeTo(wh / 1000, 1e-9));
    });

    test('a bigger array scales the day linearly (no hidden caps)', () {
      double kwh(int n) => DailyYieldCalculator.forPlane(
        day: DateTime.utc(2026, 4, 1),
        latitudeDeg: 51.45,
        longitudeDeg: -2.59,
        plane: const PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
        spec: kWp.copyWith(panelCount: n),
      ).kWh;
      expect(kwh(10), closeTo(kwh(1) * 10, 1e-9));
    });
  });
}
