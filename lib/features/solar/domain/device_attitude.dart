import 'dart:math' as math;

import 'irradiance.dart';
import 'vec3.dart';

/// Which side of the phone stands in for the panel's face.
enum PanelFace {
  /// Aim the back of the phone like a camera (rear camera on iPhone).
  back,

  /// Lay the phone on the panel, screen up.
  screen,
}

/// How much to trust the compass. Maps the platform's magnetometer accuracy.
enum CompassAccuracy { unreliable, low, medium, high }

/// The raw attitude reading from the native layer, before any convention is
/// assumed. Both platforms give a rotation matrix plus gravity in device
/// coordinates (x = right, y = top of the phone, z = out of the screen):
///  - Android `getRotationMatrixFromVector`: device -> world, world = ENU;
///  - iOS `CMAttitude.rotationMatrix`: world = X north, Y west, Z up (NWU).
/// Which way round the iOS matrix maps is decided from gravity rather than
/// assumed, so a convention mistake cannot silently mirror every reading.
class RawAttitude {
  const RawAttitude({
    required this.matrix,
    required this.gravity,
    required this.worldFrame,
    required this.trueNorth,
    required this.accuracy,
  });

  final Mat3 matrix;

  /// Gravity direction in device coordinates (points down).
  final Vec3 gravity;

  /// 'ENU' or 'NWU'.
  final String worldFrame;

  /// Whether the platform already referenced azimuth to true north.
  final bool trueNorth;
  final CompassAccuracy accuracy;

  static RawAttitude? fromChannel(Object? event) {
    if (event is! Map) return null;
    final Object? m = event['m'];
    final Object? g = event['g'];
    if (m is! List || m.length != 9 || g is! List || g.length != 3) return null;
    final List<double> mm = <double>[
      for (final Object? v in m) (v as num).toDouble(),
    ];
    final int acc = (event['accuracy'] as num?)?.toInt() ?? 0;
    return RawAttitude(
      matrix: Mat3(mm),
      gravity: Vec3(
        (g[0] as num).toDouble(),
        (g[1] as num).toDouble(),
        (g[2] as num).toDouble(),
      ),
      worldFrame: event['frame'] == 'NWU' ? 'NWU' : 'ENU',
      trueNorth: event['north'] == 'true',
      accuracy: CompassAccuracy.values[acc.clamp(0, 3)],
    );
  }
}

/// A resolved attitude: device axes expressed in East-North-Up.
class DeviceAttitude {
  const DeviceAttitude({
    required this.deviceToEnu,
    required this.trueNorth,
    required this.accuracy,
  });

  final Mat3 deviceToEnu;
  final bool trueNorth;
  final CompassAccuracy accuracy;

  static const Mat3 _nwuToEnu = Mat3(<double>[0, -1, 0, 1, 0, 0, 0, 0, 1]);

  static DeviceAttitude resolve(RawAttitude raw) {
    final Mat3 toFrame = _deviceToFrame(raw.matrix, raw.gravity);
    final Mat3 toEnu = raw.worldFrame == 'NWU'
        ? _nwuToEnu.multiply(toFrame)
        : toFrame;
    return DeviceAttitude(
      deviceToEnu: toEnu,
      trueNorth: raw.trueNorth,
      accuracy: raw.accuracy,
    );
  }

  /// Picks M or its transpose: whichever carries device gravity to world
  /// "down" (both world frames have z up).
  static Mat3 _deviceToFrame(Mat3 m, Vec3 gravity) {
    final Vec3 g = gravity.normalized();
    final double errM = (m.apply(g) - Vec3.down).length;
    final Mat3 t = m.transpose();
    final double errT = (t.apply(g) - Vec3.down).length;
    return errM <= errT ? m : t;
  }

  /// Unit vector out of the screen, in ENU.
  Vec3 get screenNormal => deviceToEnu.apply(const Vec3(0, 0, 1)).normalized();

  Vec3 faceNormal(PanelFace face) =>
      face == PanelFace.screen ? screenNormal : -screenNormal;

  /// Orientation of the chosen face, with [declinationDeg] added when the
  /// platform reported magnetic rather than true north.
  PlaneOrientation plane(
    PanelFace face, {
    double declinationDeg = 0,
    double fallbackAzimuth = 180,
  }) {
    final PlaneOrientation p = PlaneOrientation.fromNormal(
      faceNormal(face),
      fallbackAzimuth: fallbackAzimuth,
    );
    if (trueNorth) return p;
    return PlaneOrientation(
      tiltDeg: p.tiltDeg,
      azimuthDeg: wrap360(p.azimuthDeg + declinationDeg),
    );
  }

  /// Rotates a device-frame vector into true-north ENU.
  Vec3 toTrueEnu(Vec3 device, {double declinationDeg = 0}) {
    final Vec3 v = deviceToEnu.apply(device);
    if (trueNorth || declinationDeg == 0) return v;
    // Magnetic ENU -> true ENU: rotate about up by -declination
    // (azimuths grow clockwise, so true = magnetic + declination).
    final double d = deg2rad(declinationDeg);
    final double c = math.cos(d);
    final double s = math.sin(d);
    return Vec3(v.x * c + v.y * s, -v.x * s + v.y * c, v.z);
  }
}

/// How far a plane is from facing the sun, and which way to move it.
class SunAlignment {
  const SunAlignment({
    required this.offsetDeg,
    required this.tiltChangeDeg,
    required this.turnDeg,
  });

  /// Angle between the face normal and the sun, degrees (0 = facing it).
  final double offsetDeg;

  /// Tilt to add to face the sun (positive = tilt further from flat).
  final double tiltChangeDeg;

  /// Clockwise turn to face the sun's azimuth (positive = turn right).
  final double turnDeg;

  static SunAlignment compute(
    PlaneOrientation plane, {
    required double sunZenithDeg,
    required double sunAzimuthDeg,
  }) {
    final PlaneOrientation sunPlane = PlaneOrientation(
      tiltDeg: sunZenithDeg,
      azimuthDeg: sunAzimuthDeg,
    );
    final double offset = plane.normal.angleTo(sunPlane.normal);
    final double turn = plane.tiltDeg < 2
        ? 0
        : angleDiff(sunAzimuthDeg, plane.azimuthDeg);
    return SunAlignment(
      offsetDeg: offset,
      tiltChangeDeg: sunZenithDeg - plane.tiltDeg,
      turnDeg: turn,
    );
  }
}

/// 16-point compass label for an azimuth.
String compassPoint(double azimuthDeg) {
  const List<String> pts = <String>[
    'N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', //
    'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW',
  ];
  return pts[((wrap360(azimuthDeg) + 11.25) ~/ 22.5) % 16];
}
