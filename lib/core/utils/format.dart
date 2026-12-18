import '../../features/solar/domain/device_attitude.dart';
import '../../features/solar/domain/vec3.dart';

/// Display formatting. Estimates are rounded on purpose: showing "2.8 kW"
/// rather than "2,843.27 W" is part of not over-claiming precision.
abstract final class Fmt {
  static String power(double watts) =>
      watts.isFinite ? _scaled(watts, 'W', kiloDigits: 1) : '–';

  static String energy(double wattHours) =>
      wattHours.isFinite ? _scaled(wattHours, 'Wh', kiloDigits: 2) : '–';

  /// x.x unit below 100, whole units below 1000, then kilo-units with two
  /// decimals (and [kiloDigits] from 10 k). Each tier is chosen by the value
  /// AS ROUNDED for display, so 99.97 W reads "100 W", never "100.0 W".
  static String _scaled(double v, String unit, {required int kiloDigits}) {
    bool under(double x, int digits, double limit) =>
        (double.parse(x.abs().toStringAsFixed(digits))) < limit;
    if (under(v, 1, 100)) return '${v.toStringAsFixed(1)} $unit';
    if (v.abs().round() < 1000) return '${v.round()} $unit';
    final double k = v / 1000;
    if (kiloDigits == 1 && !under(k, 2, 10)) {
      return '${k.toStringAsFixed(1)} k$unit';
    }
    return '${k.toStringAsFixed(2)} k$unit';
  }

  static String kWh(double kwh) =>
      '${kwh.toStringAsFixed(kwh >= 10 ? 1 : 2)} kWh';

  static String irradiance(double wm2) =>
      wm2.isFinite ? '${wm2.round()} W/m²' : '–';

  static String deg(double d, {int digits = 0}) =>
      '${d.toStringAsFixed(digits)}°';

  /// Rounded, then wrapped: 359.6° reads "0° N", never "360° N".
  static String azimuth(double az) =>
      '${wrap360(az).round() % 360}° ${compassPoint(az)}';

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
