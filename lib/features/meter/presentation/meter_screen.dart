import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/screenshot/screenshot_mode.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../panels/data/profiles_controller.dart';
import '../../panels/domain/panel_profile.dart';
import '../../review/review_prompter.dart';
import '../../sensors/data/sensor_source.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../sessions/data/records_controller.dart';
import '../../sessions/domain/records.dart';
import '../../settings/data/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../solar/domain/device_attitude.dart';
import '../data/meter_controller.dart';
import '../data/recording_controller.dart';
import '../domain/meter_engine.dart';
import 'session_summary_sheet.dart';
import 'widgets/power_gauge.dart';

class MeterScreen extends ConsumerWidget {
  const MeterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MeterReading r = ref.watch(meterProvider);
    return SensorHold(
      holder: 'meter',
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Solar Energy Meter'),
          actions: <Widget>[
            IconButton(
              tooltip: 'How the estimate works',
              icon: const Icon(Icons.info_outline),
              onPressed: () => context.push(Routes.howItWorks),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            0,
            AppSpace.md,
            AppSpace.lg,
          ),
          children: <Widget>[
            _StatusChips(reading: r),
            const SizedBox(height: AppSpace.sm),
            ..._banners(context, ref, r),
            _PowerCard(reading: r),
            const SizedBox(height: AppSpace.md),
            _PlaneCard(reading: r),
            const SizedBox(height: AppSpace.md),
            const _SessionCard(),
            const SizedBox(height: AppSpace.md),
            _SunCard(reading: r),
            const SizedBox(height: AppSpace.sm),
            const EstimateNote(),
          ],
        ),
      ),
    );
  }

  List<Widget> _banners(BuildContext context, WidgetRef ref, MeterReading r) {
    final LocationInfo loc = ref.watch(locationProvider);
    final List<Widget> out = <Widget>[];
    void add(Widget w) => out
      ..add(w)
      ..add(const SizedBox(height: AppSpace.sm));
    final Color warn = context.palette.warn;

    if (!r.hasLocation) {
      final bool canAsk =
          loc.status == LocationStatus.needsPermission ||
          loc.status == LocationStatus.locating;
      add(
        NoticeBanner(
          icon: Icons.location_off_outlined,
          color: warn,
          text: loc.status == LocationStatus.locating
              ? 'Finding your approximate location…'
              : 'The sun\'s position needs your location. Allow it, or type one in Settings.',
          actionLabel: loc.status == LocationStatus.locating
              ? null
              : canAsk
              ? 'Allow'
              : loc.status == LocationStatus.manualMissing
              ? 'Enter'
              : 'Settings',
          onAction: () {
            if (loc.status == LocationStatus.manualMissing) {
              context.go(Routes.settings);
            } else if (canAsk) {
              ref.read(locationProvider.notifier).request();
            } else {
              ref.read(locationProvider.notifier).openSettings();
            }
          },
        ),
      );
    }
    final CompassAccuracy? c = r.compass;
    if (c != null &&
        (c == CompassAccuracy.unreliable || c == CompassAccuracy.low)) {
      add(
        NoticeBanner(
          icon: Icons.explore_outlined,
          color: warn,
          text:
              'Compass needs calibrating: wave the phone in a figure-of-eight, away from metal and magnets.',
        ),
      );
    }
    if (r.azimuthUncorrected) {
      add(
        NoticeBanner(
          icon: Icons.explore_off_outlined,
          text:
              'Direction is magnetic, not true north. Allow location, or set your magnetic declination in Settings.',
          actionLabel: 'Settings',
          onAction: () => context.go(Routes.settings),
        ),
      );
    }
    if (r.skyStatus == SkyStatus.denied) {
      add(
        NoticeBanner(
          icon: Icons.no_photography_outlined,
          color: warn,
          text:
              'Camera access is off, so sky brightness is set by hand (${ref.watch(settingsProvider).manualSky.label}).',
          actionLabel: 'Allow',
          onAction: () => ref.read(locationProvider.notifier).openSettings(),
        ),
      );
    }
    if (r.skyStatus == SkyStatus.sensorFailed) {
      add(
        NoticeBanner(
          icon: Icons.cloud_off_outlined,
          color: warn,
          text:
              'The brightness sensor is not responding, so sky brightness is set by hand (${ref.watch(settingsProvider).manualSky.label}).',
          actionLabel: 'Settings',
          onAction: () => context.go(Routes.settings),
        ),
      );
    }
    return out;
  }
}

class _StatusChips extends ConsumerWidget {
  const _StatusChips({required this.reading});
  final MeterReading reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LocationInfo loc = ref.watch(locationProvider);
    final SensorCapabilities? caps = ref.watch(capabilitiesProvider).value;
    final String locLabel = switch (loc.status) {
      LocationStatus.manual => 'Manual location',
      LocationStatus.ok => 'Location',
      LocationStatus.locating => loc.cached ? 'Last location' : 'Locating…',
      _ => loc.fix != null ? 'Last location' : 'No location',
    };
    final String skyLabel = skyStatusLabel(
      reading.skyStatus,
      caps,
      ref.watch(settingsProvider).manualSky.label,
    );
    final String? compass = reading.compass == null
        ? null
        : switch (reading.compass!) {
            CompassAccuracy.high => 'Compass good',
            CompassAccuracy.medium => 'Compass OK',
            CompassAccuracy.low => 'Compass weak',
            CompassAccuracy.unreliable => 'Compass off',
          };
    Widget chip(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(right: AppSpace.sm),
      child: Chip(
        avatar: Icon(i, size: 16),
        label: Text(t),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          chip(
            reading.hasLocation ? Icons.location_on : Icons.location_off,
            locLabel,
          ),
          chip(Icons.wb_cloudy_outlined, skyLabel),
          if (compass != null) chip(Icons.explore_outlined, compass),
        ],
      ),
    );
  }
}

String skyStatusLabel(
  SkyStatus s,
  SensorCapabilities? caps,
  String manualLabel,
) {
  final String sensor = brightnessSensorIsCamera(caps)
      ? 'Camera'
      : 'Light sensor';
  return switch (s) {
    SkyStatus.sensor => '$sensor live',
    SkyStatus.sensorSaturated => '$sensor at max',
    SkyStatus.sensorHolding => '$sensor (holding)',
    SkyStatus.waiting => 'Reading sky…',
    SkyStatus.manual => 'Sky: $manualLabel',
    SkyStatus.noSensor => 'Sky: $manualLabel',
    SkyStatus.denied => 'Sky: $manualLabel',
    SkyStatus.sensorFailed => 'Sky: $manualLabel',
  };
}

class _PowerCard extends ConsumerWidget {
  const _PowerCard({required this.reading});
  final MeterReading reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PanelProfile profile = ref.watch(activeProfileProvider);
    final TextTheme t = Theme.of(context).textTheme;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double rated = profile.spec.ratedWattsTotal;
    final MeterReading r = reading;
    final bool night = r.isNight;
    final double clearWatts = r.skyFactor > 0
        ? r.output.acWatts / r.skyFactor
        : r.output.acWatts;

    return SectionCard(
      child: Column(
        children: <Widget>[
          Semantics(
            label: 'Estimated output ${Fmt.power(r.output.acWatts)}',
            child: PowerGauge(
              fraction: rated > 0 ? r.output.acWatts / rated : 0,
              ghost: rated > 0 ? clearWatts / rated : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'ESTIMATED OUTPUT',
                    style: t.labelSmall?.copyWith(
                      letterSpacing: 1.2,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  FittedBox(
                    child: Text(
                      r.hasLocation ? '≈ ${Fmt.power(r.output.acWatts)}' : '–',
                      style: t.displayMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    r.hasLocation
                        ? '${Fmt.irradiance(r.irradiance)} on the panel'
                        : 'Waiting for location',
                    style: t.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          if (night)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                'The sun is below the horizon. See the day forecast for tomorrow\'s estimate.',
                textAlign: TextAlign.center,
                style: t.bodySmall,
              ),
            ),
          const SizedBox(height: AppSpace.sm),
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            onTap: () => context.go(Routes.panels),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xs),
              child: Text(
                '${profile.name} · ${profile.summary}',
                style: t.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          _SkyBar(reading: r),
          const SizedBox(height: AppSpace.md),
          // Equal thirds, labels wrap: at 320 pt with xxxLarge text the three
          // unconstrained columns overflowed the row.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Stat(
                  label: 'Clear-sky on panel',
                  value: Fmt.irradiance(r.clearPlane.total),
                  crossAxisAlignment: CrossAxisAlignment.center,
                ),
              ),
              Expanded(
                child: Stat(
                  label: 'Cell temp.',
                  value: r.output.cellTempC.isFinite
                      ? '${r.output.cellTempC.round()} °C'
                      : '–',
                  crossAxisAlignment: CrossAxisAlignment.center,
                ),
              ),
              Expanded(
                child: Stat(
                  label: 'Of rated',
                  value: rated > 0
                      ? Fmt.percent(r.output.acWatts / rated)
                      : '–',
                  crossAxisAlignment: CrossAxisAlignment.center,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: r.hasLocation
                      ? () => _saveReading(context, ref, r, profile)
                      : null,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save reading'),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: r.hasLocation
                      ? () => context.push(Routes.day)
                      : null,
                  icon: const Icon(Icons.today_outlined),
                  label: const Text('Day forecast'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _saveReading(
    BuildContext context,
    WidgetRef ref,
    MeterReading r,
    PanelProfile profile,
  ) async {
    final DateTime now = ref.read(clockProvider)();
    final SensorCapabilities? caps = ref.read(capabilitiesProvider).value;
    final SavedReading reading = SavedReading(
      id: 'r${now.microsecondsSinceEpoch}',
      time: now,
      watts: r.output.acWatts,
      irradiance: r.irradiance,
      skyFactor: r.skyFactor,
      skyLabel: skyStatusLabel(
        r.skyStatus,
        caps,
        ref.read(settingsProvider).manualSky.label,
      ),
      tiltDeg: r.plane.tiltDeg,
      azimuthDeg: r.plane.azimuthDeg,
      sunElevationDeg: r.sun?.elevationDeg ?? 0,
      profileName: profile.name,
    );
    bool saved = true;
    try {
      await ref.read(readingsProvider.notifier).add(reading);
    } on ArgumentError {
      saved = false; // Non-finite values: nothing meaningful to keep.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Reading saved to History'
                : 'No valid reading to save yet. Try again in a moment.',
          ),
        ),
      );
  }
}

class _SkyBar extends StatelessWidget {
  const _SkyBar({required this.reading});
  final MeterReading reading;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final double f = reading.skyFactor.clamp(0.0, 1.0);
    final String note = switch (reading.skyStatus) {
      SkyStatus.sensorSaturated => 'Sensor at its limit: treated as full sun',
      SkyStatus.sensorHolding =>
        'Sensor facing away from the sky: holding last value',
      SkyStatus.waiting => 'Waiting for the brightness sensor',
      SkyStatus.manual ||
      SkyStatus.noSensor ||
      SkyStatus.denied ||
      SkyStatus.sensorFailed => 'Set by hand in Settings',
      SkyStatus.sensor => 'Measured brightness vs. a clear sky',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text('Sky factor', style: t.labelLarge),
            const Spacer(),
            Text(Fmt.percent(f), style: t.labelLarge),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: f, minHeight: 8),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(note, style: t.bodySmall),
      ],
    );
  }
}

class _PlaneCard extends ConsumerWidget {
  const _PlaneCard({required this.reading});
  final MeterReading reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings s = ref.watch(settingsProvider);
    final PanelProfile profile = ref.watch(activeProfileProvider);
    final TextTheme t = Theme.of(context).textTheme;
    final MeterReading r = reading;
    final bool hasSaved = profile.orientation != null;
    final SettingsController ctl = ref.read(settingsProvider.notifier);

    return SectionCard(
      title: 'Panel angle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SegmentedButton<PlaneSource>(
            segments: <ButtonSegment<PlaneSource>>[
              const ButtonSegment<PlaneSource>(
                value: PlaneSource.live,
                label: Text('Phone (live)'),
                icon: Icon(Icons.screen_rotation_alt),
              ),
              ButtonSegment<PlaneSource>(
                value: PlaneSource.saved,
                label: const Text('Saved panel'),
                icon: const Icon(Icons.push_pin_outlined),
                enabled: hasSaved,
              ),
            ],
            selected: <PlaneSource>{
              hasSaved ? s.planeSource : PlaneSource.live,
            },
            onSelectionChanged: (Set<PlaneSource> v) =>
                ctl.update((AppSettings x) => x.copyWith(planeSource: v.first)),
          ),
          if (r.planeOrigin == PlaneOrigin.live) ...<Widget>[
            const SizedBox(height: AppSpace.sm),
            SegmentedButton<PanelFace>(
              segments: const <ButtonSegment<PanelFace>>[
                ButtonSegment<PanelFace>(
                  value: PanelFace.back,
                  label: Text('Aim the back'),
                ),
                ButtonSegment<PanelFace>(
                  value: PanelFace.screen,
                  label: Text('Lay on panel'),
                ),
              ],
              selected: <PanelFace>{s.panelFace},
              onSelectionChanged: (Set<PanelFace> v) =>
                  ctl.update((AppSettings x) => x.copyWith(panelFace: v.first)),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              s.panelFace == PanelFace.back
                  ? 'Point the back of the phone the way a panel would face.'
                  : 'Lay the phone flat on the panel, screen up.',
              style: t.bodySmall,
            ),
          ],
          if (r.planeOrigin == PlaneOrigin.assumedFlat)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                'No orientation sensor available, so a flat panel is assumed. Save a tilt and direction in Panels.',
                style: t.bodySmall,
              ),
            ),
          const SizedBox(height: AppSpace.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: <Widget>[
              Stat(
                label: 'Tilt',
                value: Fmt.deg(r.plane.tiltDeg),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
              Stat(
                label: 'Facing',
                value: r.plane.tiltDeg < 2
                    ? 'Flat'
                    : Fmt.azimuth(r.plane.azimuthDeg),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
              Stat(
                label: 'Off the sun',
                value: r.alignment == null
                    ? '–'
                    : Fmt.deg(r.alignment!.offsetDeg),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
            ],
          ),
          if (r.alignment != null &&
              r.planeOrigin == PlaneOrigin.live) ...<Widget>[
            const SizedBox(height: AppSpace.sm),
            Text(_hint(r), textAlign: TextAlign.center, style: t.bodySmall),
          ],
        ],
      ),
    );
  }

  String _hint(MeterReading r) {
    final SunAlignment a = r.alignment!;
    if (a.offsetDeg < 5) {
      return 'Facing the sun: this is the most this spot can get right now.';
    }
    final List<String> parts = <String>[];
    if (a.tiltChangeDeg.abs() >= 3) {
      parts.add(
        a.tiltChangeDeg > 0
            ? 'tilt ${a.tiltChangeDeg.round()}° steeper'
            : 'tilt ${(-a.tiltChangeDeg).round()}° flatter',
      );
    }
    if (a.turnDeg.abs() >= 5) {
      parts.add(
        'turn ${a.turnDeg.abs().round()}° ${a.turnDeg > 0 ? 'clockwise' : 'anticlockwise'}',
      );
    }
    if (parts.isEmpty) return 'Nearly facing the sun.';
    return 'To face the sun: ${parts.join(' and ')}.';
  }
}

class _SunCard extends StatelessWidget {
  const _SunCard({required this.reading});
  final MeterReading reading;

  @override
  Widget build(BuildContext context) {
    final MeterReading r = reading;
    return SectionCard(
      title: 'Sun right now',
      child: Wrap(
        spacing: AppSpace.lg,
        runSpacing: AppSpace.md,
        children: <Widget>[
          Stat(
            label: 'Elevation',
            value: r.sun == null
                ? '–'
                : Fmt.deg(r.sun!.elevationDeg, digits: 1),
          ),
          Stat(
            label: 'Direction',
            value: r.sun == null ? '–' : Fmt.azimuth(r.sun!.azimuthDeg),
          ),
          Stat(label: 'Clear-sky beam', value: Fmt.irradiance(r.clearSky.dni)),
          Stat(
            label: 'Clear-sky on ground',
            value: Fmt.irradiance(r.clearSky.ghi),
          ),
          if (r.fix != null)
            Stat(label: 'Location', value: Fmt.latLon(r.fix!.lat, r.fix!.lon)),
        ],
      ),
    );
  }
}

class _SessionCard extends ConsumerWidget {
  const _SessionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final RecordingState? rec = ref.watch(recordingProvider);
    final TextTheme t = Theme.of(context).textTheme;
    if (rec == null) {
      return SectionCard(
        title: 'Measuring session',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Record the estimated energy while you hold or move the phone. Keep the app open: time in the background is not counted.',
              style: t.bodySmall,
            ),
            const SizedBox(height: AppSpace.sm),
            FilledButton.icon(
              onPressed: () => ref
                  .read(recordingProvider.notifier)
                  .start(ref.read(activeProfileProvider)),
              icon: const Icon(Icons.fiber_manual_record),
              label: const Text('Start session'),
            ),
          ],
        ),
      );
    }
    final DateTime now = ref.watch(
      meterProvider.select((MeterReading m) => m.time),
    );
    return SectionCard(
      title: 'Recording…',
      trailing: Text(
        Fmt.duration(now.difference(rec.startedAt)),
        style: t.titleSmall,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: <Widget>[
              Stat(
                label: 'Energy',
                value: Fmt.energy(rec.integrator.wattHours),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
              Stat(
                label: 'Average',
                value: Fmt.power(rec.integrator.averageWatts),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
              Stat(
                label: 'Peak',
                value: Fmt.power(rec.integrator.peakWatts),
                crossAxisAlignment: CrossAxisAlignment.center,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          FilledButton.tonalIcon(
            onPressed: () => _stop(context, ref),
            icon: const Icon(Icons.stop),
            label: const Text('Stop'),
          ),
        ],
      ),
    );
  }

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    final MeasurementSession? draft = ref
        .read(recordingProvider.notifier)
        .stop();
    if (draft == null) return;
    final MeasurementSession? toSave =
        await showModalBottomSheet<MeasurementSession>(
          context: context,
          isScrollControlled: true,
          // Only the sheet's own buttons close it, so a stray swipe cannot
          // throw a session away.
          isDismissible: false,
          enableDrag: false,
          builder: (_) => SessionSummarySheet(session: draft),
        );
    if (toSave == null) return;
    try {
      await ref.read(sessionsProvider.notifier).add(toSave);
    } on ArgumentError {
      // Not persistable (cannot happen today: the integrator sanitises
      // watts). Say so rather than lose the session silently.
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This session could not be saved')),
      );
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Session saved to History')));
    // A completed, saved session is the app's value moment. Never in
    // screenshot runs (no store sheet in marketing captures).
    if (!screenshotModeEnabled) {
      await ref
          .read(reviewControllerProvider)
          .maybeAsk(ReviewMoment.sessionSaved);
    }
  }
}
