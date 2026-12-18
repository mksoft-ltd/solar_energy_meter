import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/panel_profile.dart';

class ProfilesController extends Notifier<List<PanelProfile>> {
  @override
  List<PanelProfile> build() {
    final Object? raw = ref
        .read(localStoreProvider)
        .readJson(StoreKeys.profiles);
    if (raw is! List) return const <PanelProfile>[];
    return <PanelProfile>[
      for (final Object? j in raw) ?PanelProfile.fromJson(j),
    ];
  }

  /// Encode first, then state, then write: an unencodable profile (NaN)
  /// throws without changing anything.
  Future<void> _save(List<PanelProfile> list) async {
    final String json = LocalStore.encode(<Object?>[
      for (final PanelProfile p in list) p.toJson(),
    ]);
    state = List<PanelProfile>.unmodifiable(list);
    await ref.read(localStoreProvider).writeEncoded(StoreKeys.profiles, json);
  }

  String newId() => 'p${ref.read(clockProvider)().microsecondsSinceEpoch}';

  /// Adds or replaces by id. The first profile created becomes active.
  Future<void> upsert(PanelProfile p) async {
    final List<PanelProfile> list = List<PanelProfile>.of(state);
    final int i = list.indexWhere((PanelProfile x) => x.id == p.id);
    if (i >= 0) {
      list[i] = p;
    } else {
      list.add(p);
    }
    await _save(list);
    if (ref.read(settingsProvider).activeProfileId == null ||
        i < 0 && list.length == 1) {
      await ref.read(settingsProvider.notifier).setActiveProfile(p.id);
    }
  }

  Future<void> delete(String id) async {
    await _save(<PanelProfile>[
      for (final PanelProfile p in state)
        if (p.id != id) p,
    ]);
    if (ref.read(settingsProvider).activeProfileId == id) {
      await ref
          .read(settingsProvider.notifier)
          .setActiveProfile(state.isEmpty ? null : state.first.id);
    }
  }
}

final NotifierProvider<ProfilesController, List<PanelProfile>>
profilesProvider = NotifierProvider<ProfilesController, List<PanelProfile>>(
  ProfilesController.new,
);

/// The profile the meter uses (the built-in fallback until one exists).
final Provider<PanelProfile> activeProfileProvider = Provider<PanelProfile>((
  Ref ref,
) {
  final List<PanelProfile> list = ref.watch(profilesProvider);
  final String? id = ref.watch(
    settingsProvider.select((s) => s.activeProfileId),
  );
  for (final PanelProfile p in list) {
    if (p.id == id) return p;
  }
  return list.isNotEmpty ? list.first : PanelProfile.fallback;
});
