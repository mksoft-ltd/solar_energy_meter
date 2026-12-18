import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../meter/domain/meter_engine.dart';
import '../../sensors/data/sensor_source.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../settings/data/settings_controller.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/irradiance.dart';
import '../../solar/domain/vec3.dart';

/// Lay the phone on the panel (screen up) and capture its tilt and the
/// direction it faces. Pops with a [PlaneOrientation].
class CaptureAngleScreen extends ConsumerStatefulWidget {
  const CaptureAngleScreen({super.key});

  @override
  ConsumerState<CaptureAngleScreen> createState() => _CaptureAngleScreenState();
}

class _CaptureAngleScreenState extends ConsumerState<CaptureAngleScreen> {
  /// About 2 s of readings at 15 Hz.
  static const int _window = 30;
  final List<PlaneOrientation> _recent = <PlaneOrientation>[];
  DeviceAttitude? _att;

  /// Spread of the recent readings, or null until the window is full.
  (double, double)? _spread() {
    if (_recent.length < _window) return null;
    double tMin = 999, tMax = -999, aMax = 0;
    final double a0 = _recent.last.azimuthDeg;
    for (final PlaneOrientation p in _recent) {
      tMin = math.min(tMin, p.tiltDeg);
      tMax = math.max(tMax, p.tiltDeg);
      aMax = math.max(aMax, angleDiff(p.azimuthDeg, a0).abs());
    }
    return (tMax - tMin, aMax);
  }

  @override
  Widget build(BuildContext context) {
    final SensorCapabilities? caps = ref.watch(capabilitiesProvider).value;
    final double? platformDecl = ref.watch(platformDeclinationProvider).value;
    final TextTheme t = Theme.of(context).textTheme;

    ref.listen<AsyncValue<RawAttitude?>>(orientationProvider, (
      _,
      AsyncValue<RawAttitude?> next,
    ) {
      final RawAttitude? raw = next.value;
      if (raw == null) return;
      final DeviceAttitude a = DeviceAttitude.resolve(raw);
      final double decl = MeterEngine.declination(
        a,
        platformDecl,
        ref.read(settingsProvider),
      );
      setState(() {
        _att = a;
        _recent.add(a.plane(PanelFace.screen, declinationDeg: decl));
        if (_recent.length > _window) _recent.removeAt(0);
      });
    });
    final DeviceAttitude? att = _att;
    final PlaneOrientation? live = _recent.isEmpty ? null : _recent.last;
    final (double, double)? spread = _spread();
    final bool steady =
        spread != null &&
        spread.$1 < 1.5 &&
        (live!.tiltDeg < 3 || spread.$2 < 4);
    final bool noSensor = caps != null && !caps.orientation;

    return SensorHold(
      holder: 'capture',
      child: Scaffold(
        appBar: AppBar(title: const Text('Measure panel angle')),
        body: ListView(
          padding: const EdgeInsets.all(AppSpace.lg),
          children: <Widget>[
            Icon(
              Icons.screen_rotation_alt,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              noSensor
                  ? 'This phone has no orientation sensor. Enter the tilt and direction by hand instead.'
                  : 'Lay the phone flat on the panel, screen up, and keep it still. '
                        'Keep it away from the metal frame where you can: metal upsets the compass.',
              textAlign: TextAlign.center,
              style: t.bodyLarge,
            ),
            const SizedBox(height: AppSpace.xl),
            if (!noSensor)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: <Widget>[
                  Stat(
                    label: 'Tilt',
                    value: live == null ? '–' : Fmt.deg(live.tiltDeg),
                    crossAxisAlignment: CrossAxisAlignment.center,
                  ),
                  Stat(
                    label: 'Facing',
                    value: live == null
                        ? '–'
                        : (live.tiltDeg < 2
                              ? 'Flat'
                              : Fmt.azimuth(live.azimuthDeg)),
                    crossAxisAlignment: CrossAxisAlignment.center,
                  ),
                ],
              ),
            const SizedBox(height: AppSpace.lg),
            if (att != null &&
                (att.accuracy == CompassAccuracy.low ||
                    att.accuracy == CompassAccuracy.unreliable))
              NoticeBanner(
                icon: Icons.explore_outlined,
                color: context.palette.warn,
                text:
                    'Compass needs calibrating: wave the phone in a figure-of-eight, then lay it down again.',
              ),
            const SizedBox(height: AppSpace.md),
            if (!noSensor)
              FilledButton.icon(
                onPressed: steady
                    ? () => Navigator.of(context).pop(live)
                    : null,
                icon: Icon(steady ? Icons.check : Icons.hourglass_top),
                label: Text(steady ? 'Use this angle' : 'Hold still…'),
              ),
          ],
        ),
      ),
    );
  }
}
