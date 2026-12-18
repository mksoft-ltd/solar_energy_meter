import 'dart:math' as math;

import 'solar_position.dart';
import 'vec3.dart';

/// Mean solar constant (W/m², WMO/Kopp & Lean 2011).
const double kSolarConstant = 1361.0;

/// Clear-sky irradiance at ground level, W/m².
class ClearSky {
  const ClearSky({
    required this.dni,
    required this.dhi,
    required this.ghi,
    required this.airMass,
  });

  /// Direct normal (beam) irradiance.
  final double dni;

  /// Diffuse horizontal irradiance.
  final double dhi;

  /// Global horizontal irradiance.
  final double ghi;

  /// Pressure-corrected air mass; infinity when the sun is down.
  final double airMass;

  static const ClearSky dark = ClearSky(
    dni: 0,
    dhi: 0,
    ghi: 0,
    airMass: double.infinity,
  );
}

/// Simple, well-documented clear-sky model (as taught by PVEducation):
///  - air mass: Kasten & Young (1989), scaled for site altitude by the
///    barometric pressure ratio;
///  - beam: Meinel-type attenuation with the Laue (1970) altitude term,
///    `DNI = I0 * [(1 - 0.14h) * 0.7^(AM^0.678) + 0.14h]`, h in km;
///  - diffuse: 10% of beam, the same model's standard assumption.
/// It describes a typical cloudless day. Real clear days vary by about
/// ±15% with haze, humidity and dust, which is one reason every figure in
/// the app is labelled an estimate.
abstract final class ClearSkyModel {
  static const double diffuseFraction = 0.10;

  static double airMass(double zenithDeg, {double altitudeM = 0}) {
    if (zenithDeg >= 90) return double.infinity;
    final double z = zenithDeg;
    final double am =
        1 / (math.cos(deg2rad(z)) + 0.50572 * math.pow(96.07995 - z, -1.6364));
    return am * math.exp(-math.max(0, altitudeM) / 8434.5);
  }

  /// Extraterrestrial normal irradiance for an Earth-Sun distance in AU.
  static double extraterrestrial(double distanceAu) =>
      kSolarConstant / (distanceAu * distanceAu);

  static ClearSky compute(SunPosition sun, {double altitudeM = 0}) {
    if (!sun.isUp) return ClearSky.dark;
    final double am = airMass(sun.zenithDeg, altitudeM: altitudeM);
    final double h = (math.max(0, altitudeM) / 1000).clamp(0.0, 9.0);
    final double i0 = extraterrestrial(sun.earthSunDistanceAu);
    final double dni =
        i0 * ((1 - 0.14 * h) * math.pow(0.7, math.pow(am, 0.678)) + 0.14 * h);
    final double dhi = diffuseFraction * dni;
    final double ghi = dni * math.cos(deg2rad(sun.zenithDeg)) + dhi;
    return ClearSky(dni: dni, dhi: dhi, ghi: ghi, airMass: am);
  }
}

/// Orientation of a flat surface: tilt from horizontal and the compass
/// direction its face points to (true north = 0, east = 90, south = 180).
class PlaneOrientation {
  const PlaneOrientation({required this.tiltDeg, required this.azimuthDeg});

  final double tiltDeg;
  final double azimuthDeg;

  /// Unit normal (the direction the face points) in East-North-Up.
  Vec3 get normal {
    final double b = deg2rad(tiltDeg);
    final double g = deg2rad(azimuthDeg);
    return Vec3(
      math.sin(b) * math.sin(g),
      math.sin(b) * math.cos(g),
      math.cos(b),
    );
  }

  /// Converts a face normal back to tilt/azimuth. A face pointing straight up
  /// has no meaningful azimuth; [fallbackAzimuth] is kept then.
  static PlaneOrientation fromNormal(Vec3 n, {double fallbackAzimuth = 180}) {
    final Vec3 u = n.normalized();
    final double tilt = rad2deg(math.acos(u.z.clamp(-1.0, 1.0)));
    final double horiz = math.sqrt(u.x * u.x + u.y * u.y);
    final double az = horiz < 1e-6
        ? fallbackAzimuth
        : wrap360(rad2deg(math.atan2(u.x, u.y)));
    return PlaneOrientation(tiltDeg: tilt, azimuthDeg: az);
  }

  Map<String, Object> toJson() => <String, Object>{
    'tilt': tiltDeg,
    'azimuth': azimuthDeg,
  };

  static PlaneOrientation? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? t = j['tilt'];
    final Object? a = j['azimuth'];
    if (t is! num || a is! num) return null;
    return PlaneOrientation(tiltDeg: t.toDouble(), azimuthDeg: a.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      other is PlaneOrientation &&
      other.tiltDeg == tiltDeg &&
      other.azimuthDeg == azimuthDeg;

  @override
  int get hashCode => Object.hash(tiltDeg, azimuthDeg);
}

/// Irradiance on a tilted plane ("plane of array"), W/m².
class PlaneIrradiance {
  const PlaneIrradiance({
    required this.beam,
    required this.diffuse,
    required this.reflected,
    required this.incidenceDeg,
  });

  final double beam;
  final double diffuse;
  final double reflected;

  /// Angle between the sun and the plane's normal, degrees.
  final double incidenceDeg;

  double get total => beam + diffuse + reflected;

  static const PlaneIrradiance zero = PlaneIrradiance(
    beam: 0,
    diffuse: 0,
    reflected: 0,
    incidenceDeg: 90,
  );
}

/// Transposes clear-sky irradiance onto a plane: beam by the cosine of the
/// incidence angle, isotropic sky diffuse, and isotropic ground reflection.
abstract final class PlaneOfArray {
  static PlaneIrradiance compute({
    required SunPosition sun,
    required ClearSky sky,
    required PlaneOrientation plane,
    double albedo = 0.2,
  }) {
    final Vec3 n = plane.normal;
    final double cosInc = n.dot(sun.direction);
    final double incidence = rad2deg(math.acos(cosInc.clamp(-1.0, 1.0)));
    if (!sun.isUp) {
      return PlaneIrradiance(
        beam: 0,
        diffuse: 0,
        reflected: 0,
        incidenceDeg: incidence,
      );
    }
    final double cosTilt = math.cos(deg2rad(plane.tiltDeg));
    final double beam = sky.dni * math.max(0.0, cosInc);
    final double diffuse = sky.dhi * (1 + cosTilt) / 2;
    final double reflected =
        sky.ghi * albedo.clamp(0.0, 1.0) * (1 - cosTilt) / 2;
    return PlaneIrradiance(
      beam: beam,
      diffuse: diffuse,
      reflected: reflected,
      incidenceDeg: incidence,
    );
  }
}
