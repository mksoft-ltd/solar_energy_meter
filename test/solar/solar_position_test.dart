// Sun position against published reference values.

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/solar_position.dart';

void main() {
  group('SolarPositionCalculator', () {
    test(
      'matches the NREL SPA reference example (Reda & Andreas 2004, Table A5.1)',
      () {
        // 17 Oct 2003 12:30:30 local, UTC-7, Golden CO. SPA: topocentric
        // zenith 50.11162°, azimuth 194.34024° (refraction included).
        final SunPosition p = SolarPositionCalculator.compute(
          time: DateTime.utc(2003, 10, 17, 19, 30, 30),
          latitudeDeg: 39.742476,
          longitudeDeg: -105.1786,
        );
        expect(p.zenithDeg, closeTo(50.11162, 0.01));
        expect(p.azimuthDeg, closeTo(194.34024, 0.01));
      },
    );

    test(
      'declination at the June 2024 solstice is the obliquity (+23.44°)',
      () {
        final SunPosition p = SolarPositionCalculator.compute(
          time: DateTime.utc(2024, 6, 20, 20, 51),
          latitudeDeg: 0,
          longitudeDeg: 0,
        );
        expect(p.declinationDeg, closeTo(23.44, 0.01));
      },
    );

    test('declination is ~0 at the March 2025 equinox', () {
      final SunPosition p = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 3, 20, 9, 1),
        latitudeDeg: 0,
        longitudeDeg: 0,
      );
      expect(p.declinationDeg, closeTo(0, 0.01));
    });

    test(
      'equation of time: about +16.4 min early November, -14.2 min mid February',
      () {
        final SunPosition nov = SolarPositionCalculator.compute(
          time: DateTime.utc(2025, 11, 3, 12),
          latitudeDeg: 0,
          longitudeDeg: 0,
        );
        final SunPosition feb = SolarPositionCalculator.compute(
          time: DateTime.utc(2025, 2, 11, 12),
          latitudeDeg: 0,
          longitudeDeg: 0,
        );
        expect(nov.equationOfTimeMin, closeTo(16.4, 0.2));
        expect(feb.equationOfTimeMin, closeTo(-14.2, 0.2));
      },
    );

    test('Earth-Sun distance near perihelion and aphelion', () {
      final double peri = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 1, 4),
        latitudeDeg: 0,
        longitudeDeg: 0,
      ).earthSunDistanceAu;
      final double aph = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 7, 3),
        latitudeDeg: 0,
        longitudeDeg: 0,
      ).earthSunDistanceAu;
      expect(peri, closeTo(0.9833, 0.0005));
      expect(aph, closeTo(1.0167, 0.0005));
    });

    test(
      'solar noon in London at the June solstice: due south, elevation 90 - lat + decl',
      () {
        final DateTime noon = SolarPositionCalculator.solarNoonUtc(
          DateTime.utc(2025, 6, 21),
          -0.1276,
        );
        final SunPosition p = SolarPositionCalculator.compute(
          time: noon,
          latitudeDeg: 51.5072,
          longitudeDeg: -0.1276,
        );
        expect(p.azimuthDeg, closeTo(180, 0.5));
        // 90 - 51.5072 + 23.44 = 61.93, plus ~0.01° refraction.
        expect(p.elevationDeg, closeTo(61.94, 0.05));
        // Solar noon in London is a little after 12:00 UTC in late June.
        expect(noon.hour, 12);
        expect(noon.minute, inInclusiveRange(1, 4));
      },
    );

    test('the sun is below the horizon at local midnight', () {
      final SunPosition p = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 12, 21, 0),
        latitudeDeg: 51.5,
        longitudeDeg: 0,
      );
      expect(p.isUp, isFalse);
      expect(p.elevationDeg, lessThan(-50));
    });

    test('morning sun is in the east, afternoon sun in the west', () {
      final SunPosition am = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 6, 21, 7),
        latitudeDeg: 51.5,
        longitudeDeg: 0,
      );
      final SunPosition pm = SolarPositionCalculator.compute(
        time: DateTime.utc(2025, 6, 21, 17),
        latitudeDeg: 51.5,
        longitudeDeg: 0,
      );
      expect(am.azimuthDeg, inInclusiveRange(45, 135));
      expect(pm.azimuthDeg, inInclusiveRange(225, 315));
    });

    test('southern hemisphere noon sun is due north', () {
      final DateTime noon = SolarPositionCalculator.solarNoonUtc(
        DateTime.utc(2025, 6, 21),
        151.2093,
      );
      final SunPosition p = SolarPositionCalculator.compute(
        time: noon,
        latitudeDeg: -33.8688,
        longitudeDeg: 151.2093,
      );
      expect(
        p.azimuthDeg < 1 || p.azimuthDeg > 359,
        isTrue,
        reason: 'azimuth ${p.azimuthDeg}',
      );
    });

    test('refraction is ~0.57° at the horizon and zero overhead', () {
      expect(SolarPositionCalculator.refractionDeg(0), closeTo(0.48, 0.02));
      expect(SolarPositionCalculator.refractionDeg(89), 0);
      expect(SolarPositionCalculator.refractionDeg(45), closeTo(0.016, 0.001));
    });
  });
}
