import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../panels/domain/panel_profile.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../sessions/domain/records.dart';
import '../../solar/domain/energy_integrator.dart';

class RecordingState {
  const RecordingState({
    required this.startedAt,
    required this.profile,
    required this.integrator,
    required this.revision,
  });
  final DateTime startedAt;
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
      profile: profile,
      integrator: EnergyIntegrator(),
      revision: 0,
    );
    ref.read(sensorDemandProvider.notifier).acquire(holder);
  }

  void addSample(DateTime t, double watts) {
    final RecordingState? s = state;
    if (s == null) return;
    s.integrator.add(t, watts);
    state = RecordingState(
      startedAt: s.startedAt,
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
    final DateTime end = ref.read(clockProvider)();
    final EnergyIntegrator i = s.integrator;
    return MeasurementSession(
      id: 's${end.microsecondsSinceEpoch}',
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
          (p.time.difference(s.startedAt).inMilliseconds / 1000, p.watts),
      ],
    );
  }
}

final NotifierProvider<RecordingController, RecordingState?> recordingProvider =
    NotifierProvider<RecordingController, RecordingState?>(
      RecordingController.new,
    );
