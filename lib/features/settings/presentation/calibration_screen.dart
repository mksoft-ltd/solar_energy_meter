import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../meter/data/meter_controller.dart';
import '../../meter/domain/meter_engine.dart';
import '../../sensors/data/sensor_source.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/irradiance.dart';
import '../../solar/domain/sky_factor.dart';
import '../data/settings_controller.dart';
import '../domain/app_settings.dart';

/// Optional: tunes the brightness sensor's gain so the sky factor reads
/// 100% under a clear sky, or matches a reference instrument.
class CalibrationScreen extends ConsumerWidget {
  const CalibrationScreen({super.key});

  static String kindLabel(BrightnessSensorKind k) => switch (k) {
    BrightnessSensorKind.lightSensor => 'Light sensor',
    BrightnessSensorKind.cameraBack => 'Rear camera',
    BrightnessSensorKind.cameraFront => 'Front camera',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MeterReading r = ref.watch(meterProvider);
    final AppSettings s = ref.watch(settingsProvider);
    final SensorCapabilities? caps = ref.watch(capabilitiesProvider).value;
    final BrightnessSample? sample = ref.watch(brightnessProvider).value;
    final TextTheme t = Theme.of(context).textTheme;

    final bool noSensor = caps != null && !caps.anyBrightness;
    final bool sensorOff = s.skySource != SkySource.sensor;

    Widget body;
    if (noSensor) {
      body = const Text(
        'This phone has no usable brightness sensor, so there is nothing to calibrate.',
      );
    } else if (sensorOff) {
      body = const Text(
        'Turn on sky brightness measuring in Settings to calibrate the sensor.',
      );
    } else if (!r.hasLocation || r.sun == null || !r.sun!.isUp) {
      body = const Text(
        'Calibration needs your location and the sun above the horizon.',
      );
    } else {
      final double gain = sample == null ? 1 : s.gainFor(sample.kind);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SectionCard(
            child: Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.md,
              children: <Widget>[
                Stat(
                  label: 'Sensor',
                  value: sample == null ? 'Waiting…' : kindLabel(sample.kind),
                ),
                Stat(
                  label: 'Reading',
                  value: sample == null
                      ? '–'
                      : '${sample.lux.round()} lx${sample.saturated ? ' (max)' : ''}',
                ),
                Stat(label: 'Sky factor', value: Fmt.percent(r.skyFactor)),
                Stat(label: 'Gain', value: '× ${gain.toStringAsFixed(2)}'),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Text('Clear-sky calibration', style: t.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            'On a cloudless day, in the open with nothing shading the phone, hold it so the sun is '
            'not shining straight into the ${caps?.camera == true ? 'camera' : 'sensor'} (about 45° away '
            'from the sun works well), then tap the button. The sky factor will then read 100% under that sky.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: AppSpace.sm),
          FilledButton(
            onPressed: sample == null
                ? null
                : () => _clearSky(context, ref, sample, s),
            child: const Text('The sky is clear: calibrate now'),
          ),
          const SizedBox(height: AppSpace.lg),
          Text('Match a reference reading', style: t.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            'If you have a pyranometer or a solar irradiance meter, hold both at the same angle and enter '
            'its reading. The plane used is the meter\'s current panel angle.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: AppSpace.sm),
          OutlinedButton(
            onPressed: sample == null
                ? null
                : () => _reference(context, ref, sample, s, r),
            child: const Text('Enter a reference W/m²'),
          ),
          const SizedBox(height: AppSpace.lg),
          if (s.calibrationGains.isNotEmpty)
            TextButton(
              onPressed: () async {
                for (final BrightnessSensorKind k
                    in s.calibrationGains.keys.toList()) {
                  await ref.read(settingsProvider.notifier).setGain(k, null);
                }
              },
              child: const Text('Reset calibration'),
            ),
        ],
      );
    }

    return SensorHold(
      holder: 'calibrate',
      child: Scaffold(
        appBar: AppBar(title: const Text('Calibrate sensor')),
        body: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: <Widget>[
            Text(
              'Calibration is optional. It improves how the app compares brightness with a clear sky; '
              'it does not turn the phone into a measuring instrument.',
              style: t.bodySmall,
            ),
            const SizedBox(height: AppSpace.md),
            body,
          ],
        ),
      ),
    );
  }

  /// Clear-sky irradiance on the sensor's own face right now.
  static double _clearOnSensor(
    WidgetRef ref,
    BrightnessSample sample,
    AppSettings s,
    MeterReading r,
  ) {
    final MeterController m = ref.read(meterProvider.notifier);
    final DeviceAttitude? att = m.latestAttitude;
    final double decl = MeterEngine.declination(
      att,
      ref.read(platformDeclinationProvider).value,
      s,
    );
    final PlaneOrientation plane = MeterEngine.sensorPlane(
      sample.kind,
      att,
      decl,
    );
    return PlaneOfArray.compute(
      sun: r.sun!,
      sky: r.clearSky,
      plane: plane,
      albedo: s.albedo,
    ).total;
  }

  static void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _clearSky(
    BuildContext context,
    WidgetRef ref,
    BrightnessSample sample,
    AppSettings s,
  ) async {
    final MeterReading r = ref.read(meterProvider);
    if (sample.saturated) {
      return _say(
        context,
        'The sensor is at its limit. Turn it a little further from the sun and try again.',
      );
    }
    final double? g = SkyFactorModel.gainForClearSky(
      sample: sample,
      clearIrradianceOnSensor: _clearOnSensor(ref, sample, s, r),
    );
    if (g == null) {
      return _say(
        context,
        'That reading is too far from a clear sky to calibrate from. Is it really cloudless?',
      );
    }
    await ref.read(settingsProvider.notifier).setGain(sample.kind, g);
    if (context.mounted) {
      _say(context, 'Calibrated (gain × ${g.toStringAsFixed(2)})');
    }
  }

  Future<void> _reference(
    BuildContext context,
    WidgetRef ref,
    BrightnessSample sample,
    AppSettings s,
    MeterReading r,
  ) async {
    final TextEditingController c = TextEditingController();
    final double? known = await showDialog<double>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Reference reading'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'W/m²'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, parseNum(c.text)),
            child: const Text('Use'),
          ),
        ],
      ),
    );
    c.dispose();
    if (known == null || !context.mounted) return;
    final MeterReading now = ref.read(meterProvider);
    final double clearPanel = now.clearPlane.total;
    if (clearPanel < 20) {
      return _say(context, 'Too little sun on the panel angle to calibrate.');
    }
    final double target = known / clearPanel;
    if (target <= 0 || target > 1) {
      return _say(
        context,
        'That is more than a clear sky would give at this angle (${clearPanel.round()} W/m²).',
      );
    }
    final double? g = SkyFactorModel.gainForFactor(
      sample: sample,
      clearIrradianceOnSensor: _clearOnSensor(ref, sample, s, now),
      targetFactor: target,
    );
    if (g == null) {
      return _say(context, 'Could not calibrate from that reading.');
    }
    await ref.read(settingsProvider.notifier).setGain(sample.kind, g);
    if (context.mounted) {
      _say(context, 'Calibrated (gain × ${g.toStringAsFixed(2)})');
    }
  }
}
