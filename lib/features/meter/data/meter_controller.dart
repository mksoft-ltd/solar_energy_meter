import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../panels/data/profiles_controller.dart';
import '../../sensors/data/sensor_source.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../settings/data/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/irradiance.dart';
import '../../solar/domain/sky_factor.dart';
import '../../solar/domain/solar_position.dart';
import '../domain/meter_engine.dart';
import 'recording_controller.dart';

/// Recomputes the reading four times a second while the sensors are on,
/// and feeds the recorder.
///
/// Riverpod 3 PAUSES a provider nobody listens to, and with it the sensor
/// streams it listens to: their events then buffer unbounded and replay in a
/// burst. A measuring session keeps running on other tabs, so this provider
/// must always have a listener that is never paused: [keepMeterLive], held
/// by SolarApp for the app's lifetime. Native sensor lifetime is governed by
/// [sensorsOnProvider], not by who listens here.
class MeterController extends Notifier<MeterReading> {
  static const Duration tick = Duration(milliseconds: 250);

  /// A brightness reading older than this is not used.
  static const Duration staleAfter = Duration(seconds: 3);

  /// With no brightness reading for this long, stop "waiting" and use the
  /// manual sky condition, labelled as such.
  static const Duration sensorTimeout = Duration(seconds: 8);

  DeviceAttitude? _attitude;
  BrightnessSample? _sample;
  bool _brightnessDenied = false;

  /// The brightness stream failed for any reason other than a denial.
  bool _brightnessFailed = false;

  /// Monotonic time the meter started waiting for a brightness reading.
  Duration? _waitingSince;
  final Smoother _smoother = Smoother();

  @override
  MeterReading build() {
    final DateTime Function() clock = ref.read(clockProvider);
    ref.listen<AsyncValue<RawAttitude?>>(orientationProvider, (
      _,
      AsyncValue<RawAttitude?> next,
    ) {
      final RawAttitude? raw = next.value;
      _attitude = raw == null ? null : DeviceAttitude.resolve(raw);
    }, fireImmediately: true);
    ref.listen<AsyncValue<BrightnessSample?>>(brightnessProvider, (
      _,
      AsyncValue<BrightnessSample?> next,
    ) {
      _brightnessDenied = next.hasError && next.error is SensorDeniedException;
      // Any other terminal error (no camera, the camera would not start):
      // the manual condition, labelled, never "waiting" for ever.
      _brightnessFailed = next.hasError && !_brightnessDenied;
      _sample = next.hasError ? null : next.value;
      // A reading, a restart or the sensors going off: the wait starts over.
      if (!next.hasError) _waitingSince = null;
    }, fireImmediately: true);
    // Recompute promptly when settings or the profile change.
    ref.listen(settingsProvider, (_, _) => _tick());
    ref.listen(activeProfileProvider, (_, _) => _tick());
    ref.listen(locationProvider, (_, _) => _tick());

    Timer? timer;
    void sync(bool on) {
      timer?.cancel();
      timer = on ? Timer.periodic(tick, (_) => _tick()) : null;
      if (!on) {
        _smoother.reset();
        _waitingSince = null;
        // A session spans the gap; its clock is corrected on resume.
        ref.read(recordingProvider.notifier).markGap();
      }
    }

    ref.listen<bool>(
      sensorsOnProvider,
      (_, bool on) => sync(on),
      fireImmediately: true,
    );
    ref.onDispose(() => timer?.cancel());
    Future<void>.microtask(_tick);
    return MeterReading.empty(clock());
  }

  /// Sky factor and its provenance for this instant.
  (double, SkyStatus) _sky(
    DateTime now,
    AppSettings s,
    SensorCapabilities? caps,
    double? decl,
  ) {
    final double manual = s.manualSky.factor;
    if (s.skySource == SkySource.manual) return (manual, SkyStatus.manual);
    if (caps != null && !caps.anyBrightness) {
      return (manual, SkyStatus.noSensor);
    }
    if (_brightnessDenied) return (manual, SkyStatus.denied);
    if (_brightnessFailed) return (manual, SkyStatus.sensorFailed);
    final BrightnessSample? b = _sample;
    final double? held = _smoother.value;
    if (b == null || now.difference(b.time) > staleAfter) {
      return held != null ? (held, SkyStatus.sensorHolding) : _wait(manual);
    }
    final GeoFixLike? fix = _fix();
    if (fix == null) {
      return (
        held ?? manual,
        held != null ? SkyStatus.sensorHolding : SkyStatus.waiting,
      );
    }
    final SunPosition sun = SolarPositionCalculator.compute(
      time: now,
      latitudeDeg: fix.lat,
      longitudeDeg: fix.lon,
    );
    final double? raw = MeterEngine.rawSkyFactor(
      sample: b,
      sun: sun,
      clearSky: ClearSkyModel.compute(sun, altitudeM: fix.altM),
      attitude: _attitude,
      declinationDeg: decl ?? 0,
      settings: s,
    );
    if (raw == null || !raw.isFinite) {
      return held != null
          ? (held, SkyStatus.sensorHolding)
          : (manual, SkyStatus.waiting);
    }
    final double v = _smoother.add(raw, now);
    return (v, b.saturated ? SkyStatus.sensorSaturated : SkyStatus.sensor);
  }

  /// "Waiting" for at most [sensorTimeout]; then the manual condition,
  /// labelled. A stream that never emits (what Dart sees when native fails
  /// a listen) must not leave an assumed sky dressed as a pending reading.
  (double, SkyStatus) _wait(double manual) {
    final Duration now = ref.read(monotonicClockProvider)();
    final Duration since = _waitingSince ??= now;
    return now - since >= sensorTimeout
        ? (manual, SkyStatus.sensorFailed)
        : (manual, SkyStatus.waiting);
  }

  GeoFixLike? _fix() {
    final f = ref.read(locationProvider).fix;
    return f == null ? null : (lat: f.lat, lon: f.lon, altM: f.altM);
  }

  void _tick() {
    final DateTime now = ref.read(clockProvider)();
    final AppSettings s = ref.read(settingsProvider);
    final SensorCapabilities? caps = ref.read(capabilitiesProvider).value;
    final double? platformDecl = ref.read(platformDeclinationProvider).value;
    final double decl = MeterEngine.declination(_attitude, platformDecl, s);
    final (double factor, SkyStatus status) = _sky(now, s, caps, decl);
    final MeterReading r = MeterEngine.compute(
      now: now,
      fix: ref.read(locationProvider).fix,
      settings: s,
      profile: ref.read(activeProfileProvider),
      attitude: _attitude,
      platformDeclination: platformDecl,
      skyFactor: factor,
      skyStatus: status,
    );
    state = r;
    final RecordingController rec = ref.read(recordingProvider.notifier);
    if (rec.isRecording && ref.read(sensorsOnProvider)) {
      rec.addSample(now, r.output.acWatts);
    }
  }

  /// The current brightness sample, for calibration.
  BrightnessSample? get latestSample => _sample;
  DeviceAttitude? get latestAttitude => _attitude;
}

typedef GeoFixLike = ({double lat, double lon, double altM});

final NotifierProvider<MeterController, MeterReading> meterProvider =
    NotifierProvider<MeterController, MeterReading>(MeterController.new);

/// The app-lifetime subscription that keeps [meterProvider] - and through it
/// the sensor streams - active on every screen. A container subscription is
/// never paused by TickerMode or by a screen being disposed, unlike a
/// widget's. Close it only when the app goes away.
ProviderSubscription<MeterReading> keepMeterLive(ProviderContainer c) =>
    c.listen<MeterReading>(meterProvider, (_, _) {});
