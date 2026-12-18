// SEC-1 (docs/audits/security.md): the saved last fix is coarsened to
// 0.01° (~1.1 km) so a backup or a forensic copy never holds a precise home
// position; and that coarsening is far below the solar model's own error.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/solar_position.dart';

void main() {
  final DateTime t = DateTime.utc(2026, 6, 21, 11, 40);

  test('the persisted fix is rounded to 0.01° and the nearest metre', () {
    final GeoFix precise = GeoFix(
      lat: 51.454512345,
      lon: -2.587934567,
      altM: 23.678,
      time: t,
    );
    final Map<String, Object> j = precise.toJson();
    expect(j['lat'], 51.45);
    expect(j['lon'], -2.59);
    expect(j['alt'], 24.0);
    // What actually lands in SharedPreferences: no extra digits.
    expect(jsonEncode(j), isNot(contains('51.4545')));
    expect(jsonEncode(j), isNot(contains('2.5879')));
    final GeoFix back = GeoFix.fromJson(jsonDecode(jsonEncode(j)))!;
    expect(back.lat, 51.45);
    expect(back.lon, -2.59);
    expect(back.time.millisecondsSinceEpoch, t.millisecondsSinceEpoch);
  });

  test('rounding at the worst case (0.005° on both axes) moves the sun '
      'and the clear-sky estimate by far less than the model error', () {
    for (final (double lat, double lon) site in <(double, double)>[
      (51.455, -2.585), // Bristol
      (-33.865, 151.205), // Sydney
      (64.145, -21.945), // Reykjavik (low sun)
      (1.355, 103.825), // Singapore (sun near overhead)
    ]) {
      for (int h = 6; h <= 18; h += 2) {
        final DateTime at = DateTime.utc(2026, 3, 20, h);
        final SunPosition a = SolarPositionCalculator.compute(
          time: at,
          latitudeDeg: site.$1,
          longitudeDeg: site.$2,
        );
        final SunPosition b = SolarPositionCalculator.compute(
          time: at,
          latitudeDeg: site.$1 + 0.005,
          longitudeDeg: site.$2 + 0.005,
        );
        expect((a.zenithDeg - b.zenithDeg).abs(), lessThan(0.01));
        if (a.zenithDeg > 85) continue; // night / grazing: no output anyway
        double poa(SunPosition s) => PlaneOfArray.compute(
          sun: s,
          sky: ClearSkyModel.compute(s),
          plane: const PlaneOrientation(tiltDeg: 30, azimuthDeg: 180),
        ).total;
        final double rel = (poa(a) - poa(b)).abs() / poa(a);
        // The model is quoted at ±15%; this is under a tenth of a percent.
        expect(rel, lessThan(0.001), reason: '$site at $at');
      }
    }
  });
}
