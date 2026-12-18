import 'dart:math' as math;

/// One point of a recorded power curve.
class PowerSample {
  const PowerSample(this.time, this.watts, {this.monotonic});

  /// Wall-clock time, for labelling only.
  final DateTime time;
  final double watts;

  /// Monotonic elapsed time, when the caller has one.
  final Duration? monotonic;

  /// Position on the integration timebase: [monotonic] when supplied,
  /// otherwise the wall clock.
  Duration get elapsed =>
      monotonic ?? Duration(microseconds: time.microsecondsSinceEpoch);
}

/// Accumulates energy from a stream of power readings with the trapezoid
/// rule. A gap longer than [maxGap] (the app was in the background, the
/// screen locked) contributes nothing: the app does not guess what happened
/// while it was not measuring.
///
/// Pass a monotonic [add] `elapsed` (the app does): segment lengths then come
/// from it and a wall-clock step in either direction changes nothing. Without
/// it the wall clock is the timebase, and a sample earlier than the last one
/// is ignored.
class EnergyIntegrator {
  EnergyIntegrator({
    this.maxGap = const Duration(seconds: 10),
    this.maxStoredPoints = 360,
  });

  final Duration maxGap;

  /// The stored curve is decimated to at most this many points.
  final int maxStoredPoints;

  PowerSample? _last;
  double _wattHours = 0;
  double _peak = 0;
  Duration _measured = Duration.zero;
  final List<PowerSample> _curve = <PowerSample>[];
  int _stride = 1;
  int _sinceStored = 0;

  double get wattHours => _wattHours;
  double get peakWatts => _peak;

  /// Time actually covered by measured segments.
  Duration get measuredDuration => _measured;

  double get averageWatts => _measured.inMicroseconds == 0
      ? 0
      : _wattHours * 3600 / (_measured.inMicroseconds / 1e6);

  List<PowerSample> get curve => List<PowerSample>.unmodifiable(_curve);

  void add(DateTime time, double watts, {Duration? elapsed}) {
    final double w = watts.isFinite ? math.max(0.0, watts) : 0.0;
    final PowerSample sample = PowerSample(time, w, monotonic: elapsed);
    final PowerSample? last = _last;
    if (last != null) {
      final Duration dt = sample.elapsed - last.elapsed;
      if (dt.isNegative) return; // Out-of-order sample: ignore it.
      if (dt <= maxGap && dt > Duration.zero) {
        final double hours = dt.inMicroseconds / 3.6e9;
        _wattHours += (last.watts + w) / 2 * hours;
        _measured += dt;
      }
    }
    _last = sample;
    _peak = math.max(_peak, w);
    _store(sample);
  }

  void _store(PowerSample s) {
    if (_sinceStored++ % _stride != 0 && _curve.isNotEmpty) return;
    _curve.add(s);
    if (_curve.length > maxStoredPoints) {
      // Keep every other point and halve the sampling rate from now on.
      final List<PowerSample> kept = <PowerSample>[
        for (int i = 0; i < _curve.length; i += 2) _curve[i],
      ];
      _curve
        ..clear()
        ..addAll(kept);
      _stride *= 2;
    }
  }
}
