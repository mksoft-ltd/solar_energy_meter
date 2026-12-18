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

  /// Added to monotonic time to give SESSION time. Android's monotonic
  /// clock stops in deep sleep (a locked phone), so across a gap in which
  /// the sensors were off, the wall clock's longer span is taken instead.
  /// Only across such a gap: a wall-clock step while measuring never moves
  /// session time (BUG-3).
  Duration _offset = Duration.zero;
  bool _gapPending = false;
  DateTime? _lastWall;
  Duration? _lastMono;

  Duration _sessionNow(DateTime wall) {
    final Duration mono = ref.read(monotonicClockProvider)();
    final DateTime? w0 = _lastWall;
    final Duration? m0 = _lastMono;
    if (_gapPending && w0 != null && m0 != null) {
      final Duration wallDt = wall.difference(w0);
      final Duration monoDt = mono - m0;
      // A day bounds a wall step that happened while away.
      if (wallDt > monoDt && wallDt < const Duration(days: 1)) {
        _offset += wallDt - monoDt;
      }
    }
    _gapPending = false;
    _lastWall = wall;
    _lastMono = mono;
    return mono + _offset;
  }

  /// The sensors went off (app backgrounded, phone locked): the next sample
  /// follows a gap.
  void markGap() {
    if (state != null) _gapPending = true;
  }

  void start(PanelProfile profile) {
    if (state != null) return;
    _offset = Duration.zero;
    _gapPending = false;
    final DateTime wall = ref.read(clockProvider)();
    _lastWall = null;
    _lastMono = null;
    state = RecordingState(
      startedAt: wall,
      startedElapsed: _sessionNow(wall),
      profile: profile,
      integrator: EnergyIntegrator(),
      revision: 0,
    );
    ref.read(sensorDemandProvider.notifier).acquire(holder);
  }

  /// [t] labels the sample; its place on the timebase is session time
  /// (monotonic, plus any sleep found across a gap), so a wall-clock change
  /// mid-session is harmless.
  void addSample(DateTime t, double watts) {
    final RecordingState? s = state;
    if (s == null) return;
    s.integrator.add(t, watts, elapsed: _sessionNow(t));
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
    // The end is the start label plus session duration, so a session can
    // never end before it starts however the wall clock moved meanwhile,
    // and a screen lock is not lost from it.
    final Duration length =
        _sessionNow(ref.read(clockProvider)()) - s.startedElapsed;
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
