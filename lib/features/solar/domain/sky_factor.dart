import 'dart:math' as math;

/// What kind of brightness sensor produced a reading. Each kind is
/// calibrated separately (they differ by orders of magnitude).
enum BrightnessSensorKind {
  /// Android ambient light sensor (lux), faces out of the screen.
  lightSensor,

  /// iPhone rear camera exposure metadata.
  cameraBack,

  /// iPhone front camera exposure metadata.
  cameraFront,
}

/// A manual stand-in when no sensor is available (or the user prefers it).
enum SkyCondition {
  clear(1.0, 'Clear sun'),
  hazy(0.8, 'Hazy sun'),
  partlyCloudy(0.55, 'Broken cloud'),
  overcast(0.25, 'Overcast'),
  heavyOvercast(0.1, 'Heavy overcast'),
  shade(0.15, 'In shade');

  const SkyCondition(this.factor, this.label);

  /// Typical fraction of clear-sky irradiance.
  final double factor;
  final String label;
}

/// One brightness reading converted to an illuminance-equivalent (lux).
class BrightnessSample {
  const BrightnessSample({
    required this.kind,
    required this.lux,
    required this.saturated,
    required this.time,
  });

  final BrightnessSensorKind kind;

  /// Illuminance in lux, or an illuminance-equivalent for the camera.
  final double lux;

  /// The sensor hit its ceiling: the true light level is at least [lux].
  final bool saturated;
  final DateTime time;

  /// Android light-sensor event `{kind: lux, lux, max}`.
  static BrightnessSample? fromLux(Map<dynamic, dynamic> e, DateTime now) {
    final Object? lux = e['lux'];
    // NaN/Infinity from a misbehaving driver would poison everything
    // downstream (smoothing, saved readings), so they stop here.
    if (lux is! num || !lux.isFinite || lux < 0) return null;
    final double rawMax = (e['max'] as num?)?.toDouble() ?? 0;
    final double max = rawMax.isFinite ? rawMax : 0;
    return BrightnessSample(
      kind: BrightnessSensorKind.lightSensor,
      lux: lux.toDouble(),
      saturated: max > 0 && lux >= 0.98 * max,
      time: now,
    );
  }

  /// iOS camera event `{kind: camera, position, iso, t, n, minIso, minT, offset}`.
  static BrightnessSample? fromCamera(Map<dynamic, dynamic> e, DateTime now) {
    final double? iso = (e['iso'] as num?)?.toDouble();
    final double? t = (e['t'] as num?)?.toDouble();
    final double? n = (e['n'] as num?)?.toDouble();
    // `!(x > 0)` rather than `x <= 0`: NaN fails every comparison, and
    // CMTimeGetSeconds of an invalid CMTime is NaN.
    if (iso == null || t == null || n == null) return null;
    if (!_positiveFinite(iso) || !_positiveFinite(t) || !_positiveFinite(n)) {
      return null;
    }
    final double minIso = _finiteOr((e['minIso'] as num?)?.toDouble(), 0);
    final double minT = _finiteOr((e['minT'] as num?)?.toDouble(), 0);
    final double offset = _finiteOr((e['offset'] as num?)?.toDouble(), 0);
    final double lux = CameraExposure.illuminanceEquivalent(
      iso: iso,
      exposureS: t,
      fNumber: n,
    );
    if (!lux.isFinite) return null; // e.g. a denormal exposure time.
    // At both exposure floors and still over target: the scene is brighter
    // than the camera can meter.
    final bool atFloor = iso <= minIso * 1.05 && t <= minT * 1.05;
    return BrightnessSample(
      kind: e['position'] == 'front'
          ? BrightnessSensorKind.cameraFront
          : BrightnessSensorKind.cameraBack,
      lux: lux,
      saturated: atFloor && offset > 0.3,
      time: now,
    );
  }

  static bool _positiveFinite(double x) => x.isFinite && x > 0;

  static double _finiteOr(double? x, double fallback) =>
      x != null && x.isFinite ? x : fallback;
}

/// Exposure-meter arithmetic (ISO 2720 calibration constants).
abstract final class CameraExposure {
  /// Reflected-light meter constant K, cd/m²·s.
  static const double k = 12.5;

  /// Incident-light meter constant C (flat receptor), lux·s.
  static const double c = 250;

  /// Average scene luminance, cd/m², implied by the auto-exposure settings:
  /// N²/t = L·S/K.
  static double luminance({
    required double iso,
    required double exposureS,
    required double fNumber,
  }) => k * fNumber * fNumber / (exposureS * iso);

  /// The illuminance an incident meter would give the same exposure for:
  /// E = L·C/K (equivalent to assuming an average, mid-grey scene).
  static double illuminanceEquivalent({
    required double iso,
    required double exposureS,
    required double fNumber,
  }) => luminance(iso: iso, exposureS: exposureS, fNumber: fNumber) * c / k;

  /// EV at ISO 100, for display.
  static double ev100({
    required double iso,
    required double exposureS,
    required double fNumber,
  }) => math.log(fNumber * fNumber / exposureS * 100 / iso) / math.ln2;
}

/// Turns a brightness reading into a "sky factor": the measured light as a
/// fraction of what a clear sky would deliver to the sensor's own face.
///
/// The factor is deliberately coarse. A phone sensor has a narrow spectral
/// and angular response, an uncalibrated gain, and (for the camera) meters a
/// whole scene rather than a flat receptor. The factor therefore answers
/// "how clear / shaded is it compared with a clear day?", and the absolute
/// scale comes from the clear-sky model, never from the sensor.
abstract final class SkyFactorModel {
  /// Luminous efficacy of daylight, lm/W (global, typical clear sky).
  static const double luminousEfficacy = 110;

  static const double minGain = 0.05;
  static const double maxGain = 20;

  /// Expected illuminance on the sensor face under a clear sky.
  static double expectedClearLux(double clearIrradianceOnSensor) =>
      math.max(0.0, clearIrradianceOnSensor) * luminousEfficacy;

  /// The factor, in [0, 1], or null when there is too little clear-sky
  /// light on the sensor face to compare against (night, sensor facing the
  /// ground in deep twilight).
  static double? factor({
    required BrightnessSample sample,
    required double clearIrradianceOnSensor,
    double gain = 1,
  }) {
    final double expected = expectedClearLux(clearIrradianceOnSensor);
    if (!(expected >= 1000)) return null; // < ~9 W/m² (or NaN): not meaningful.
    if (!sample.lux.isFinite || !gain.isFinite) return null;
    final double ratio = sample.lux * gain / expected;
    if (sample.saturated) {
      return 1.0; // At least this bright: treat as clear sun.
    }
    return ratio.clamp(0.0, 1.0);
  }

  /// Gain that makes the current reading read as a clear sky ("calibrate
  /// in clear sun"). Null if the reading cannot be used.
  static double? gainForClearSky({
    required BrightnessSample sample,
    required double clearIrradianceOnSensor,
  }) {
    return gainForFactor(
      sample: sample,
      clearIrradianceOnSensor: clearIrradianceOnSensor,
      targetFactor: 1,
    );
  }

  /// Gain that makes the current reading produce [targetFactor].
  static double? gainForFactor({
    required BrightnessSample sample,
    required double clearIrradianceOnSensor,
    required double targetFactor,
  }) {
    if (sample.saturated || !(sample.lux > 0) || !sample.lux.isFinite) {
      return null;
    }
    final double expected = expectedClearLux(clearIrradianceOnSensor);
    if (expected < 1000 || targetFactor <= 0 || targetFactor > 1) return null;
    final double g = targetFactor * expected / sample.lux;
    if (g < minGain || g > maxGain) return null;
    return g;
  }
}

/// Exponential smoothing with a time constant, robust to uneven sampling.
class Smoother {
  Smoother({this.tau = const Duration(seconds: 2)});
  final Duration tau;
  double? _value;
  DateTime? _at;

  double? get value => _value;

  /// Adds a sample and returns the smoothed value. A non-finite [v] is
  /// ignored (one NaN would otherwise stick for ever, since
  /// `prev + (NaN - prev)·a` is NaN): the held value is returned unchanged,
  /// or [v] itself when nothing is held yet, so callers must still check.
  double add(double v, DateTime t) {
    if (!v.isFinite) return _value ?? v;
    final double? prev = _value;
    final DateTime? at = _at;
    if (prev == null || at == null) {
      _value = v;
    } else {
      final double dt = t.difference(at).inMicroseconds / 1e6;
      final double a = dt <= 0
          ? 0
          : 1 - math.exp(-dt / (tau.inMicroseconds / 1e6));
      _value = prev + (v - prev) * a;
    }
    _at = t;
    return _value!;
  }

  void reset() {
    _value = null;
    _at = null;
  }
}
