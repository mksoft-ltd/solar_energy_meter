import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../solar/domain/sky_factor.dart';
import '../domain/app_settings.dart';

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings.fromJson(
    ref.read(localStoreProvider).readJson(StoreKeys.settings),
  );

  /// Encodes before changing state: a value JSON cannot hold (NaN) throws
  /// here and leaves both the live settings and the stored copy unchanged.
  Future<void> update(AppSettings Function(AppSettings s) change) async {
    final AppSettings next = change(state);
    final String json = LocalStore.encode(next.toJson());
    state = next;
    await ref.read(localStoreProvider).writeEncoded(StoreKeys.settings, json);
  }

  Future<void> setManualLocation(double lat, double lon, double altM) => update(
    (AppSettings s) => s.copyWith(
      locationMode: LocationMode.manual,
      manualLat: lat,
      manualLon: lon,
      manualAltM: altM,
    ),
  );

  Future<void> setGain(BrightnessSensorKind kind, double? gain) =>
      update((AppSettings s) {
        final Map<BrightnessSensorKind, double> g =
            Map<BrightnessSensorKind, double>.of(s.calibrationGains);
        if (gain == null) {
          g.remove(kind);
        } else {
          g[kind] = gain;
        }
        return s.copyWith(calibrationGains: g);
      });

  /// `copyWith` cannot clear a nullable field, so this one is explicit.
  Future<void> setActiveProfile(String? id) async {
    final Map<String, Object?> j = state.toJson()..['activeProfileId'] = id;
    final String json = LocalStore.encode(j);
    state = AppSettings.fromJson(j);
    await ref.read(localStoreProvider).writeEncoded(StoreKeys.settings, json);
  }
}

final NotifierProvider<SettingsController, AppSettings> settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
