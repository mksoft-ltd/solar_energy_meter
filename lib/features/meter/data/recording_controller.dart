import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../panels/domain/panel_profile.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../sessions/domain/records.dart';
import '../../solar/domain/energy_integrator.dart';

class RecordingState {
  const RecordingState({
    required this.startedAt,
    required this.startedElapsed,
    required this.profile,
    required this.integrator,
    required this.revision,
  });

  /// Wall time at start: the session's label.
  final DateTime startedAt;

  /// Monotonic time at start: all durations are measured from here.
  final Duration startedElapsed;
  final PanelProfile profile;
  final EnergyIntegrator integrator;

  /// Bumped on every sample so listeners rebuild.
  final int revision;
}

/// A measuring session: integrates the live estimate into energy. Holds the
/// sensors on while it runs, so switching tabs does not stop it; the app
/// going to the background does (that stretch is simply not counted).
class RecordingController extends Notifier<RecordingState?> {
  static const String holder = 'recording';

  @override
  RecordingState? build() => null;

  bool get isRecording => state != null;

  void start(PanelProfile profile) {
    if (state != null) return;
    state = RecordingState(
      startedAt: ref.read(clockProvider)(),
      startedElapsed: ref.read(monotonicClockProvider)(),
      profile: profile,
      integrator: EnergyIntegrator(),
      revision: 0,
    );
    ref.read(sensorDemandProvider.notifier).acquire(holder);
  }

  /// [t] labels the sample; its place on the timebase is read from the
  /// monotonic clock, so a wall-clock change mid-session is harmless.
  void addSample(DateTime t, double watts) {
    final RecordingState? s = state;
    if (s == null) return;
    s.integrator.add(t, watts, elapsed: ref.read(monotonicClockProvider)());
    state = RecordingState(
      startedAt: s.startedAt,
      startedElapsed: s.startedElapsed,
      profile: s.profile,
      integrator: s.integrator,
      revision: s.revision + 1,
    );
  }

  /// Ends the session and returns it, unsaved (the user decides).
  MeasurementSession? stop() {
    final RecordingState? s = state;
    if (s == null) return null;
    state = null;
    ref.read(sensorDemandProvider.notifier).release(holder);
    // The end is the start label plus monotonic duration, so a session can
    // never end before it starts however the wall clock moved meanwhile.
    final Duration length =
        ref.read(monotonicClockProvider)() - s.startedElapsed;
    final DateTime end = s.startedAt.add(
      length.isNegative ? Duration.zero : length,
    );
    final EnergyIntegrator i = s.integrator;
    return MeasurementSession(
      id: 's${ref.read(clockProvider)().microsecondsSinceEpoch}',
      startedAt: s.startedAt,
      endedAt: end,
      profileName: s.profile.name,
      ratedWatts: s.profile.spec.ratedWattsTotal,
      wattHours: i.wattHours,
      peakWatts: i.peakWatts,
      averageWatts: i.averageWatts,
      measuredSeconds: i.measuredDuration.inSeconds,
      curve: <(double, double)>[
        for (final PowerSample p in i.curve)
          ((p.elapsed - s.startedElapsed).inMilliseconds / 1000, p.watts),
      ],
    );
  }
}

final NotifierProvider<RecordingController, RecordingState?> recordingProvider =
    NotifierProvider<RecordingController, RecordingState?>(
      RecordingController.new,
    );
