import 'irradiance.dart';
import 'panel_output.dart';
import 'solar_position.dart';

class YieldPoint {
  const YieldPoint(this.timeUtc, this.watts, this.irradiance);
  final DateTime timeUtc;
  final double watts;
  final double irradiance;
}

class DailyYield {
  const DailyYield({
    required this.kWh,
    required this.curve,
    required this.sunrise,
    required this.sunset,
  });

  /// Projected clear-sky energy for the whole day, kWh.
  final double kWh;

  /// Power through the day at [DailyYieldCalculator.step] resolution.
  final List<YieldPoint> curve;

  /// First and last steps with the sun above the horizon (null at polar
  /// night; both equal the window ends in polar day).
  final DateTime? sunrise;
  final DateTime? sunset;

  double get peakWatts =>
      curve.fold(0.0, (double m, YieldPoint p) => p.watts > m ? p.watts : m);
}

class BestOrientation {
  const BestOrientation({required this.plane, required this.kWhPerM2});
  final PlaneOrientation plane;

  /// Clear-sky irradiation on that plane over the day, kWh/m².
  final double kWhPerM2;
}

/// Projects a whole clear-sky day for a fixed plane. The day is the 24 hours
/// centred on local solar noon at the site, so the answer does not depend on
/// the phone's time zone (a manual location can be anywhere).
abstract final class DailyYieldCalculator {
  static const Duration step = Duration(minutes: 5);

  static List<(DateTime, SunPosition, ClearSky)> _sunPath({
    required DateTime day,
    required double latitudeDeg,
    required double longitudeDeg,
    required double altitudeM,
  }) {
    final DateTime noon = SolarPositionCalculator.solarNoonUtc(
      DateTime.utc(day.year, day.month, day.day),
      longitudeDeg,
    );
    final DateTime start = noon.subtract(const Duration(hours: 12));
    final int steps = const Duration(hours: 24).inMinutes ~/ step.inMinutes;
    return <(DateTime, SunPosition, ClearSky)>[
      for (int i = 0; i <= steps; i++)
        () {
          final DateTime t = start.add(step * i);
          final SunPosition s = SolarPositionCalculator.compute(
            time: t,
            latitudeDeg: latitudeDeg,
            longitudeDeg: longitudeDeg,
          );
          return (t, s, ClearSkyModel.compute(s, altitudeM: altitudeM));
        }(),
    ];
  }

  static DailyYield forPlane({
    required DateTime day,
    required double latitudeDeg,
    required double longitudeDeg,
    double altitudeM = 0,
    required PlaneOrientation plane,
    required PanelSpec spec,
    double albedo = 0.2,
    double ambientC = 20,
  }) {
    final List<(DateTime, SunPosition, ClearSky)> path = _sunPath(
      day: day,
      latitudeDeg: latitudeDeg,
      longitudeDeg: longitudeDeg,
      altitudeM: altitudeM,
    );
    final List<YieldPoint> curve = <YieldPoint>[];
    DateTime? rise;
    DateTime? set;
    for (final (DateTime t, SunPosition s, ClearSky sky) in path) {
      if (s.isUp) {
        rise ??= t;
        set = t;
      }
      final double g = PlaneOfArray.compute(
        sun: s,
        sky: sky,
        plane: plane,
        albedo: albedo,
      ).total;
      final double w = PanelOutputModel.compute(
        spec: spec,
        irradiance: g,
        ambientC: ambientC,
      ).acWatts;
      curve.add(YieldPoint(t, w, g));
    }
    return DailyYield(
      kWh: _integrate(curve),
      curve: curve,
      sunrise: rise,
      sunset: set,
    );
  }

  static double _integrate(List<YieldPoint> curve) {
    double wh = 0;
    for (int i = 1; i < curve.length; i++) {
      final double h =
          curve[i].timeUtc.difference(curve[i - 1].timeUtc).inSeconds / 3600;
      wh += (curve[i].watts + curve[i - 1].watts) / 2 * h;
    }
    return wh / 1000;
  }

  /// Fixed tilt/azimuth that collects the most clear-sky irradiance on
  /// [day] (grid search: tilt every 5°, azimuth every 10°). Optimises
  /// irradiance rather than power so the answer is independent of the spec.
  static BestOrientation bestForDay({
    required DateTime day,
    required double latitudeDeg,
    required double longitudeDeg,
    double altitudeM = 0,
    double albedo = 0.2,
  }) {
    final List<(DateTime, SunPosition, ClearSky)> path = _sunPath(
      day: day,
      latitudeDeg: latitudeDeg,
      longitudeDeg: longitudeDeg,
      altitudeM: altitudeM,
    ).where(((DateTime, SunPosition, ClearSky) e) => e.$2.isUp).toList();
    PlaneOrientation best = const PlaneOrientation(tiltDeg: 0, azimuthDeg: 180);
    double bestWh = -1;
    final double hours = step.inSeconds / 3600;
    for (int tilt = 0; tilt <= 90; tilt += 5) {
      for (int az = 0; az < 360; az += tilt == 0 ? 360 : 10) {
        final PlaneOrientation p = PlaneOrientation(
          tiltDeg: tilt.toDouble(),
          azimuthDeg: az.toDouble(),
        );
        double wh = 0;
        for (final (DateTime _, SunPosition s, ClearSky sky) in path) {
          wh +=
              PlaneOfArray.compute(
                sun: s,
                sky: sky,
                plane: p,
                albedo: albedo,
              ).total *
              hours;
        }
        if (wh > bestWh) {
          bestWh = wh;
          best = p;
        }
      }
    }
    return BestOrientation(plane: best, kWhPerM2: bestWh / 1000);
  }
}
