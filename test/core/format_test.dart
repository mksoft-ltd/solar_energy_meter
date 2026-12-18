// Display formatting. Rounding is deliberate (estimates should not look
// precise), so these pin the user-visible strings at each unit boundary.

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/utils/format.dart';
import 'package:solar_energy_meter/shared/widgets/common.dart';

void main() {
  group('power', () {
    test('watts with one decimal below 100 W', () {
      expect(Fmt.power(0), '0.0 W');
      expect(Fmt.power(42.24), '42.2 W');
      expect(Fmt.power(99.94), '99.9 W');
    });
    test('whole watts from 100 W', () {
      expect(Fmt.power(100), '100 W');
      expect(Fmt.power(812.4), '812 W');
    });
    test('kW with two decimals from 1 kW, one decimal from 10 kW', () {
      expect(Fmt.power(1000), '1.00 kW');
      expect(Fmt.power(3456), '3.46 kW');
      expect(Fmt.power(12345), '12.3 kW');
    });
    test('non-finite power is a dash, never "NaN W"', () {
      expect(Fmt.power(double.nan), '–');
      expect(Fmt.power(double.infinity), '–');
    });

    test(
      'values that round up across a unit boundary switch unit',
      () {
        expect(Fmt.power(99.97), '100 W');
        expect(Fmt.power(999.7), '1.00 kW');
        expect(Fmt.power(9999), '10.0 kW');
      },
      skip:
          'BUG-4 (cosmetic): format.dart:9-13 picks the unit before rounding: '
          '99.97 -> "100.0 W", 999.7 -> "1000 W", 9999 -> "10.00 kW"',
    );
  });

  group('energy', () {
    test('Wh with one decimal, whole Wh from 100, kWh from 1000', () {
      expect(Fmt.energy(0.04), '0.0 Wh');
      expect(Fmt.energy(12.34), '12.3 Wh');
      expect(Fmt.energy(250.4), '250 Wh');
      expect(Fmt.energy(1234), '1.23 kWh');
      expect(Fmt.energy(double.nan), '–');
    });
    test('day totals', () {
      expect(Fmt.kWh(3.456), '3.46 kWh');
      expect(Fmt.kWh(12.34), '12.3 kWh');
      expect(Fmt.kWh(0), '0.00 kWh');
    });
  });

  group('angles and places', () {
    test('azimuth with a 16-point compass label', () {
      expect(Fmt.azimuth(180), '180° S');
      expect(Fmt.azimuth(-10), '350° N');
      expect(Fmt.azimuth(22.4), '22° NNE');
      expect(Fmt.azimuth(725), '5° N');
    });

    test(
      'an azimuth just under 360 reads 0°, not 360°',
      () => expect(Fmt.azimuth(359.6), '0° N'),
      skip:
          'BUG-4 (cosmetic): format.dart:34-35 rounds after wrapping, so 359.6° '
          'shows as "360° N"',
    );

    test('hemispheres are spelled out, no minus signs', () {
      expect(Fmt.latLon(-33.8688, 151.2093), '33.869° S, 151.209° E');
      expect(Fmt.latLon(51.4545, -2.5879), '51.455° N, 2.588° W');
    });

    test('irradiance and percent are whole numbers', () {
      expect(Fmt.irradiance(812.6), '813 W/m²');
      expect(Fmt.irradiance(double.nan), '–');
      expect(Fmt.percent(0.944), '94%');
      expect(Fmt.deg(34.6), '35°');
      expect(Fmt.deg(34.64, digits: 1), '34.6°');
    });
  });

  group('time', () {
    test('durations', () {
      expect(Fmt.duration(Duration.zero), '0s');
      expect(Fmt.duration(const Duration(seconds: 59)), '59s');
      expect(Fmt.duration(const Duration(seconds: 61)), '1m 01s');
      expect(Fmt.duration(const Duration(hours: 1, minutes: 2, seconds: 5)), '1h 02m');
    });
    test('dates and clock times are zero-padded', () {
      final DateTime d = DateTime(2026, 3, 7, 9, 5);
      expect(Fmt.time(d), '09:05');
      expect(Fmt.date(d), '7 Mar 2026');
      expect(Fmt.dateTime(d), '7 Mar 2026, 09:05');
    });
  });

  group('number entry', () {
    test('accepts either decimal separator and stray spaces', () {
      expect(parseNum('51.5'), 51.5);
      expect(parseNum(' 51,5 '), 51.5);
      expect(parseNum('-0.128'), -0.128);
      expect(parseNum(''), isNull);
      expect(parseNum('abc'), isNull);
    });

    // BUG-2: double.tryParse accepts "NaN" and "Infinity". NaN then passes
    // every `d < min || d > max` range check in the panel form, the
    // location dialog, the number dialogs and calibration, and later makes
    // jsonEncode throw when the settings or profile are saved. Reachable by
    // pasting text into a numeric field.
    test(
      'rejects non-finite input',
      () {
        expect(parseNum('NaN'), isNull);
        expect(parseNum('Infinity'), isNull);
        expect(parseNum('-Infinity'), isNull);
      },
      skip:
          'BUG-2: common.dart:196 parseNum returns NaN/Infinity, which pass '
          'every range validator in the app',
    );
  });
}
