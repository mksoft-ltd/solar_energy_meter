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

  Future<void> _save(List<MeasurementSession> list) async {
    state = List<MeasurementSession>.unmodifiable(list.take(maxKept));
    await ref.read(localStoreProvider).writeJson(StoreKeys.sessions, <Object?>[
      for (final MeasurementSession s in state) s.toJson(),
    ]);
  }

  Future<void> add(MeasurementSession s) =>
      _save(<MeasurementSession>[s, ...state]);

  Future<void> replace(MeasurementSession s) => _save(<MeasurementSession>[
    for (final MeasurementSession x in state) x.id == s.id ? s : x,
  ]);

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

  Future<void> _save(List<SavedReading> list) async {
    state = List<SavedReading>.unmodifiable(list.take(maxKept));
    await ref.read(localStoreProvider).writeJson(StoreKeys.readings, <Object?>[
      for (final SavedReading s in state) s.toJson(),
    ]);
  }

  Future<void> add(SavedReading r) => _save(<SavedReading>[r, ...state]);

  Future<void> delete(String id) => _save(<SavedReading>[
    for (final SavedReading x in state)
      if (x.id != id) x,
  ]);
}

final NotifierProvider<ReadingsController, List<SavedReading>>
readingsProvider = NotifierProvider<ReadingsController, List<SavedReading>>(
  ReadingsController.new,
);
