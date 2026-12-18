import 'dart:math' as math;

/// Degrees/radians helpers used throughout the solar maths.
double deg2rad(double d) => d * math.pi / 180.0;
double rad2deg(double r) => r * 180.0 / math.pi;

/// Normalises an angle in degrees to [0, 360).
double wrap360(double d) {
  final double r = d % 360.0;
  return r < 0 ? r + 360.0 : r;
}

/// Signed smallest difference a - b in degrees, in (-180, 180].
double angleDiff(double a, double b) {
  double d = wrap360(a - b);
  if (d > 180.0) d -= 360.0;
  return d;
}

/// Immutable 3-vector. World vectors in this app are always East-North-Up
/// (x = east, y = north, z = up).
class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  static const Vec3 up = Vec3(0, 0, 1);
  static const Vec3 down = Vec3(0, 0, -1);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(x * x + y * y + z * z);
  Vec3 operator -() => Vec3(-x, -y, -z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 scale(double k) => Vec3(x * k, y * k, z * k);

  Vec3 normalized() {
    final double l = length;
    if (l == 0) return this;
    return Vec3(x / l, y / l, z / l);
  }

  /// Angle between two vectors in degrees.
  double angleTo(Vec3 o) {
    final double c = normalized().dot(o.normalized()).clamp(-1.0, 1.0);
    return rad2deg(math.acos(c));
  }

  @override
  String toString() =>
      'Vec3(${x.toStringAsFixed(4)}, ${y.toStringAsFixed(4)}, ${z.toStringAsFixed(4)})';
}

/// Row-major 3x3 matrix.
class Mat3 {
  const Mat3(this.m);
  final List<double> m;

  static const Mat3 identity = Mat3(<double>[1, 0, 0, 0, 1, 0, 0, 0, 1]);

  double at(int row, int col) => m[row * 3 + col];

  Vec3 apply(Vec3 v) => Vec3(
    m[0] * v.x + m[1] * v.y + m[2] * v.z,
    m[3] * v.x + m[4] * v.y + m[5] * v.z,
    m[6] * v.x + m[7] * v.y + m[8] * v.z,
  );

  Mat3 transpose() =>
      Mat3(<double>[m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]]);

  Mat3 multiply(Mat3 o) {
    final List<double> r = List<double>.filled(9, 0);
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 3; j++) {
        double s = 0;
        for (int k = 0; k < 3; k++) {
          s += at(i, k) * o.at(k, j);
        }
        r[i * 3 + j] = s;
      }
    }
    return Mat3(r);
  }
}
