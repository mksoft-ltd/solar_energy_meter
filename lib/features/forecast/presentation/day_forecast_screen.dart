import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../meter/data/meter_controller.dart';
import '../../meter/domain/meter_engine.dart';
import '../../panels/data/profiles_controller.dart';
import '../../panels/domain/panel_profile.dart';
import '../../sensors/data/location_service.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../sessions/presentation/power_curve.dart';
import '../../settings/data/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../solar/domain/daily_yield.dart';
import '../../solar/domain/irradiance.dart';

/// Projected clear-sky energy for a whole day at a fixed angle, plus the
/// best fixed angle for that day.
class DayForecastScreen extends ConsumerStatefulWidget {
  const DayForecastScreen({super.key});

  @override
  ConsumerState<DayForecastScreen> createState() => _DayForecastScreenState();
}

class _DayForecastScreenState extends ConsumerState<DayForecastScreen> {
  late DateTime _day;

  /// The plane is frozen when the screen opens: the phone will be moved
  /// while reading this screen.
  late final PlaneOrientation _plane;
  late final PlaneOrigin _origin;

  @override
  void initState() {
    super.initState();
    final DateTime now = ref.read(clockProvider)();
    _day = DateTime(now.year, now.month, now.day);
    final MeterReading r = ref.read(meterProvider);
    _plane = r.plane;
    _origin = r.planeOrigin;
  }

  Object? _cacheKey;
  (DailyYield, BestOrientation, DailyYield)? _cache;

  /// The grid search is ~100k irradiance evaluations: only redo it when an
  /// input that matters changes, not on every location refresh.
  (DailyYield, BestOrientation, DailyYield) _compute(
    GeoFix fix,
    PanelProfile profile,
    AppSettings s,
  ) {
    final Object key = (
      _day,
      (fix.lat * 100).round(),
      (fix.lon * 100).round(),
      fix.altM.round(),
      profile.spec.toJson().toString(),
      s.albedo,
      s.ambientC,
    );
    if (key == _cacheKey && _cache != null) return _cache!;
    DailyYield forPlane(PlaneOrientation p) => DailyYieldCalculator.forPlane(
      day: _day,
      latitudeDeg: fix.lat,
      longitudeDeg: fix.lon,
      altitudeM: fix.altM,
      plane: p,
      spec: profile.spec,
      albedo: s.albedo,
      ambientC: s.ambientC,
    );
    final BestOrientation best = DailyYieldCalculator.bestForDay(
      day: _day,
      latitudeDeg: fix.lat,
      longitudeDeg: fix.lon,
      altitudeM: fix.altM,
      albedo: s.albedo,
    );
    _cacheKey = key;
    return _cache = (forPlane(_plane), best, forPlane(best.plane));
  }

  @override
  Widget build(BuildContext context) {
    final GeoFix? fix = ref.watch(locationProvider).fix;
    final PanelProfile profile = ref.watch(activeProfileProvider);
    final AppSettings s = ref.watch(settingsProvider);
    final TextTheme t = Theme.of(context).textTheme;
    final DateTime today = () {
      final DateTime n = ref.read(clockProvider)();
      return DateTime(n.year, n.month, n.day);
    }();

    if (fix == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Day forecast')),
        body: const Center(
          child: Text('A location is needed for the forecast.'),
        ),
      );
    }

    final (DailyYield y, BestOrientation best, DailyYield bestYield) = _compute(
      fix,
      profile,
      s,
    );
    final List<(double, double)> curve = <(double, double)>[
      for (final YieldPoint p in y.curve)
        if (y.sunrise != null &&
            !p.timeUtc.isBefore(
              y.sunrise!.subtract(const Duration(minutes: 30)),
            ) &&
            !p.timeUtc.isAfter(y.sunset!.add(const Duration(minutes: 30))))
          (p.timeUtc.millisecondsSinceEpoch / 3.6e6, p.watts),
    ];
    final DateTime now = ref.read(clockProvider)();
    final String angle = _plane.tiltDeg < 2
        ? 'flat'
        : 'tilt ${Fmt.deg(_plane.tiltDeg)}, facing ${Fmt.azimuth(_plane.azimuthDeg)}';
    final String source = switch (_origin) {
      PlaneOrigin.live => 'Phone angle when you opened this',
      PlaneOrigin.saved => 'Saved panel angle',
      PlaneOrigin.assumedFlat => 'Assumed flat',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Day forecast')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.md),
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                tooltip: 'Previous day',
                onPressed: () => setState(() => _day = _shiftDays(_day, -1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  _day == today ? 'Today, ${Fmt.date(_day)}' : Fmt.date(_day),
                  textAlign: TextAlign.center,
                  style: t.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                onPressed: () => setState(() => _day = _shiftDays(_day, 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          SectionCard(
            title: 'Clear-sky day at this angle',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '≈ ${Fmt.kWh(y.kWh)}',
                  style: t.displaySmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text('${profile.name} · $angle', style: t.bodySmall),
                Text(source, style: t.bodySmall),
                const SizedBox(height: AppSpace.md),
                if (curve.length > 1)
                  SizedBox(
                    height: 160,
                    child: PowerCurve(
                      points: curve,
                      marker: _day == today
                          ? now.toUtc().millisecondsSinceEpoch / 3.6e6
                          : null,
                    ),
                  )
                else
                  const Text('The sun does not rise on this day here.'),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.md,
                  children: <Widget>[
                    Stat(label: 'Peak', value: Fmt.power(y.peakWatts)),
                    Stat(
                      label: 'Sunrise',
                      value: y.sunrise == null
                          ? '–'
                          : Fmt.time(y.sunrise!.toLocal()),
                    ),
                    Stat(
                      label: 'Sunset',
                      value: y.sunset == null
                          ? '–'
                          : Fmt.time(y.sunset!.toLocal()),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Times are in your phone\'s time zone.',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
          SectionCard(
            title: 'Best fixed angle for this day',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  best.plane.tiltDeg < 2
                      ? 'Flat'
                      : 'Tilt ${Fmt.deg(best.plane.tiltDeg)}, facing ${Fmt.azimuth(best.plane.azimuthDeg)}',
                  style: t.titleMedium,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  '≈ ${Fmt.kWh(bestYield.kWh)} on a clear day${_comparison(y.kWh, bestYield.kWh)}.',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Best for this one day only. A fixed installation is usually set for the whole year.',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const EstimateNote(
            text:
                'A cloudless-day projection from a standard clear-sky model. Real days are usually lower: '
                'cloud, haze and shading are not forecast.',
          ),
        ],
      ),
    );
  }

  static String _comparison(double yours, double best) {
    if (yours <= 0) return '';
    final int pct = (best / yours * 100 - 100).round();
    if (pct <= 1) return ' (about the same as your angle)';
    return ' ($pct% more than your angle)';
  }
}

/// Calendar-day arithmetic on a local date. Adding `Duration(days: 1)` adds
/// 24 h, but a local day is 23 h or 25 h across a daylight-saving change, so
/// stepping from one local midnight by 24 h skips or repeats a date.
/// `DateTime` normalises day overflow (31 Mar + 1 = 1 Apr).
DateTime _shiftDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);
