import '../../features/solar/domain/device_attitude.dart';
import '../../features/solar/domain/vec3.dart';

/// Display formatting. Estimates are rounded on purpose: showing "2.8 kW"
/// rather than "2,843.27 W" is part of not over-claiming precision.
abstract final class Fmt {
  static String power(double watts) {
    if (!watts.isFinite) return '–';
    final double w = watts.abs();
    if (w >= 10000) return '${(watts / 1000).toStringAsFixed(1)} kW';
    if (w >= 1000) return '${(watts / 1000).toStringAsFixed(2)} kW';
    if (w >= 100) return '${watts.round()} W';
    return '${watts.toStringAsFixed(1)} W';
  }

  static String energy(double wattHours) {
    if (!wattHours.isFinite) return '–';
    if (wattHours.abs() >= 1000) {
      return '${(wattHours / 1000).toStringAsFixed(2)} kWh';
    }
    if (wattHours.abs() >= 100) return '${wattHours.round()} Wh';
    return '${wattHours.toStringAsFixed(1)} Wh';
  }

  static String kWh(double kwh) =>
      '${kwh.toStringAsFixed(kwh >= 10 ? 1 : 2)} kWh';

  static String irradiance(double wm2) =>
      wm2.isFinite ? '${wm2.round()} W/m²' : '–';

  static String deg(double d, {int digits = 0}) =>
      '${d.toStringAsFixed(digits)}°';

  static String azimuth(double az) =>
      '${wrap360(az).round()}° ${compassPoint(az)}';

  static String percent(double f) => '${(f * 100).round()}%';

  static String duration(Duration d) {
    final int h = d.inHours;
    final int m = d.inMinutes.remainder(60);
    final int s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }

  static String time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec', //
  ];

  static String date(DateTime t) =>
      '${t.day} ${_months[t.month - 1]} ${t.year}';

  static String dateTime(DateTime t) => '${date(t)}, ${time(t)}';

  static String latLon(double lat, double lon) =>
      '${lat.abs().toStringAsFixed(3)}° ${lat >= 0 ? 'N' : 'S'}, '
      '${lon.abs().toStringAsFixed(3)}° ${lon >= 0 ? 'E' : 'W'}';
}
