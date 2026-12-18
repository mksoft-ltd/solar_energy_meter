import 'dart:math' as math;

import 'vec3.dart';

/// Where the sun is, as seen from a point on the ground.
class SunPosition {
  const SunPosition({
    required this.zenithDeg,
    required this.azimuthDeg,
    required this.declinationDeg,
    required this.equationOfTimeMin,
    required this.earthSunDistanceAu,
  });

  /// Apparent zenith angle (refraction-corrected), degrees. 0 = overhead.
  final double zenithDeg;

  /// Azimuth clockwise from true north, degrees [0, 360).
  final double azimuthDeg;

  final double declinationDeg;
  final double equationOfTimeMin;
  final double earthSunDistanceAu;

  double get elevationDeg => 90.0 - zenithDeg;
  bool get isUp => elevationDeg > 0;

  /// Unit vector pointing at the sun in East-North-Up.
  Vec3 get direction {
    final double z = deg2rad(zenithDeg);
    final double a = deg2rad(azimuthDeg);
    return Vec3(
      math.sin(z) * math.sin(a),
      math.sin(z) * math.cos(a),
      math.cos(z),
    );
  }
}

/// NOAA solar position algorithm (the one behind NOAA's Solar Calculator,
/// after Meeus, "Astronomical Algorithms"). Accurate to roughly 0.01 degrees
/// for dates between 1800 and 2100, which is far finer than anything else in
/// this app's estimate.
abstract final class SolarPositionCalculator {
  static SunPosition compute({
    required DateTime time,
    required double latitudeDeg,
    required double longitudeDeg,
  }) {
    final DateTime utc = time.toUtc();
    final double jd = utc.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
    final double t = (jd - 2451545.0) / 36525.0;

    final double l0 = wrap360(280.46646 + t * (36000.76983 + t * 0.0003032));
    final double m = 357.52911 + t * (35999.05029 - 0.0001537 * t);
    final double e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
    final double mr = deg2rad(m);
    final double c =
        math.sin(mr) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
        math.sin(2 * mr) * (0.019993 - 0.000101 * t) +
        math.sin(3 * mr) * 0.000289;
    final double trueLong = l0 + c;
    final double trueAnom = m + c;
    final double r =
        (1.000001018 * (1 - e * e)) / (1 + e * math.cos(deg2rad(trueAnom)));
    final double omega = 125.04 - 1934.136 * t;
    final double lambda =
        trueLong - 0.00569 - 0.00478 * math.sin(deg2rad(omega));
    final double eps0 =
        23 +
        (26 + ((21.448 - t * (46.815 + t * (0.00059 - t * 0.001813)))) / 60) /
            60;
    final double eps = eps0 + 0.00256 * math.cos(deg2rad(omega));
    final double decl = rad2deg(
      math.asin(math.sin(deg2rad(eps)) * math.sin(deg2rad(lambda))),
    );

    final double y = math.pow(math.tan(deg2rad(eps / 2)), 2).toDouble();
    final double l0r = deg2rad(l0);
    final double eot =
        4 *
        rad2deg(
          y * math.sin(2 * l0r) -
              2 * e * math.sin(mr) +
              4 * e * y * math.sin(mr) * math.cos(2 * l0r) -
              0.5 * y * y * math.sin(4 * l0r) -
              1.25 * e * e * math.sin(2 * mr),
        );

    final double minutesUtc =
        utc.hour * 60.0 +
        utc.minute +
        utc.second / 60.0 +
        utc.millisecond / 60000.0;
    final double tst = (minutesUtc + eot + 4 * longitudeDeg) % 1440.0;
    double hourAngle = tst / 4 - 180;
    if (hourAngle < -180) hourAngle += 360;

    final double latR = deg2rad(latitudeDeg);
    final double declR = deg2rad(decl);
    final double cosZ =
        (math.sin(latR) * math.sin(declR) +
                math.cos(latR) * math.cos(declR) * math.cos(deg2rad(hourAngle)))
            .clamp(-1.0, 1.0);
    final double zenith = rad2deg(math.acos(cosZ));

    double azimuth;
    final double denom = math.cos(latR) * math.sin(deg2rad(zenith));
    if (denom.abs() < 1e-9) {
      // At a pole or with the sun exactly overhead the azimuth is undefined.
      azimuth = latitudeDeg > 0 ? 180 : 0;
    } else {
      final double a = rad2deg(
        math
            .acos(((math.sin(latR) * cosZ) - math.sin(declR)) / denom)
            .clamp(0.0, math.pi),
      );
      azimuth = hourAngle > 0 ? wrap360(a + 180) : wrap360(540 - a);
    }

    final double apparentZenith = zenith - refractionDeg(90 - zenith);
    return SunPosition(
      zenithDeg: apparentZenith,
      azimuthDeg: azimuth,
      declinationDeg: decl,
      equationOfTimeMin: eot,
      earthSunDistanceAu: r,
    );
  }

  /// NOAA's atmospheric refraction approximation, degrees, for a true
  /// elevation in degrees (standard pressure and temperature).
  static double refractionDeg(double elevationDeg) {
    final double e = elevationDeg;
    double arcsec;
    if (e > 85) {
      arcsec = 0;
    } else if (e > 5) {
      final double te = math.tan(deg2rad(e));
      arcsec = 58.1 / te - 0.07 / math.pow(te, 3) + 0.000086 / math.pow(te, 5);
    } else if (e > -0.575) {
      arcsec = 1735 + e * (-518.2 + e * (103.4 + e * (-12.79 + e * 0.711)));
    } else {
      arcsec = -20.772 / math.tan(deg2rad(e));
    }
    return arcsec / 3600.0;
  }

  /// Approximate UTC time of local solar noon for the date of [dayUtc] at
  /// [longitudeDeg] (two passes are plenty for minute accuracy).
  static DateTime solarNoonUtc(DateTime dayUtc, double longitudeDeg) {
    final DateTime base = DateTime.utc(
      dayUtc.year,
      dayUtc.month,
      dayUtc.day,
      12,
    );
    DateTime guess = base.subtract(
      Duration(seconds: (longitudeDeg * 240).round()),
    );
    for (int i = 0; i < 2; i++) {
      final SunPosition p = compute(
        time: guess,
        latitudeDeg: 0,
        longitudeDeg: longitudeDeg,
      );
      guess = base.subtract(
        Duration(
          seconds: (longitudeDeg * 240 + p.equationOfTimeMin * 60).round(),
        ),
      );
    }
    return guess;
  }
}
