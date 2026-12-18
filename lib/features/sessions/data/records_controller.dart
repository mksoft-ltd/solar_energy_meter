import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../domain/records.dart';

/// Saved sessions, newest first. Capped so storage stays small.
class SessionsController extends Notifier<List<MeasurementSession>> {
  static const int maxKept = 200;

  @override
  List<MeasurementSession> build() {
    final Object? raw = ref
        .read(localStoreProvider)
        .readJson(StoreKeys.sessions);
    if (raw is! List) return const <MeasurementSession>[];
    return <MeasurementSession>[
      for (final Object? j in raw) ?MeasurementSession.fromJson(j),
    ];
  }

  /// Encodes first, then updates state, then writes: if the list cannot be
  /// encoded nothing changes, so one bad record can never strand the
  /// in-memory list ahead of what is on disk.
  Future<void> _save(List<MeasurementSession> list) async {
    final List<MeasurementSession> next = List<MeasurementSession>.unmodifiable(
      list.take(maxKept),
    );
    final String json = LocalStore.encode(<Object?>[
      for (final MeasurementSession s in next) s.toJson(),
    ]);
    state = next;
    await ref.read(localStoreProvider).writeEncoded(StoreKeys.sessions, json);
  }

  /// Throws [ArgumentError] (and changes nothing) for a session holding a
  /// non-finite total; non-finite curve points are dropped by `toJson`.
  Future<void> add(MeasurementSession s) async {
    if (!s.isPersistable) {
      throw ArgumentError.value(s.id, 'session', 'has non-finite values');
    }
    return _save(<MeasurementSession>[s, ...state]);
  }

  Future<void> replace(MeasurementSession s) async {
    if (!s.isPersistable) {
      throw ArgumentError.value(s.id, 'session', 'has non-finite values');
    }
    return _save(<MeasurementSession>[
      for (final MeasurementSession x in state) x.id == s.id ? s : x,
    ]);
  }

  Future<void> delete(String id) => _save(<MeasurementSession>[
    for (final MeasurementSession x in state)
      if (x.id != id) x,
  ]);
}

final NotifierProvider<SessionsController, List<MeasurementSession>>
sessionsProvider =
    NotifierProvider<SessionsController, List<MeasurementSession>>(
      SessionsController.new,
    );

class ReadingsController extends Notifier<List<SavedReading>> {
  static const int maxKept = 500;

  @override
  List<SavedReading> build() {
    final Object? raw = ref
        .read(localStoreProvider)
        .readJson(StoreKeys.readings);
    if (raw is! List) return const <SavedReading>[];
    return <SavedReading>[
      for (final Object? j in raw) ?SavedReading.fromJson(j),
    ];
  }

  /// Encode first, then state, then write (see [SessionsController._save]).
  Future<void> _save(List<SavedReading> list) async {
    final List<SavedReading> next = List<SavedReading>.unmodifiable(
      list.take(maxKept),
    );
    final String json = LocalStore.encode(<Object?>[
      for (final SavedReading s in next) s.toJson(),
    ]);
    state = next;
    await ref.read(localStoreProvider).writeEncoded(StoreKeys.readings, json);
  }

  /// Throws [ArgumentError] (and changes nothing) for a reading holding a
  /// non-finite number: JSON cannot store it, and it means nothing.
  Future<void> add(SavedReading r) async {
    if (!r.isPersistable) {
      throw ArgumentError.value(r.id, 'reading', 'has non-finite values');
    }
    return _save(<SavedReading>[r, ...state]);
  }

  Future<void> delete(String id) => _save(<SavedReading>[
    for (final SavedReading x in state)
      if (x.id != id) x,
  ]);
}

final NotifierProvider<ReadingsController, List<SavedReading>>
readingsProvider = NotifierProvider<ReadingsController, List<SavedReading>>(
  ReadingsController.new,
);
