// Regressions added in the stage-3 fix round: non-finite values never reach
// storage or strand state (BUG-1 hardening), and one bad curve point drops
// the point, not the whole saved session (TEST_PLAN observation).

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/core/utils/format.dart';
import 'package:solar_energy_meter/features/sessions/data/records_controller.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/data/settings_controller.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';

void main() {
  final DateTime now = DateTime.utc(2026, 6, 21, 12);

  ProviderContainer launch(LocalStore store) {
    final ProviderContainer c = ProviderContainer(
      overrides: baseOverrides(store: store, clock: () => now),
    );
    addTearDown(c.dispose);
    return c;
  }

  MeasurementSession session(
    String id, {
    double wh = 12.5,
    List<(double, double)> curve = const <(double, double)>[(0, 100)],
  }) => MeasurementSession(
    id: id,
    startedAt: now,
    endedAt: now.add(const Duration(minutes: 5)),
    profileName: 'Roof',
    ratedWatts: 4000,
    wattHours: wh,
    peakWatts: 200,
    averageWatts: 150,
    measuredSeconds: 300,
    curve: curve,
  );

  group('saved session curve', () {
    test('one malformed point is dropped, the session is kept', () {
      final Map<String, Object?> j = session('s1').toJson()
        ..['curve'] = <Object?>[
          <Object?>[0, 100],
          <Object?>['x', 120],
          <Object?>[60, null],
          <Object?>[120, 140],
        ];
      final MeasurementSession? s = MeasurementSession.fromJson(j);
      expect(s, isNotNull);
      expect(s!.curve, <(double, double)>[(0, 100), (120, 140)]);
    });

    test('non-finite curve points are never written', () {
      final Map<String, Object?> j = session(
        's1',
        curve: <(double, double)>[(0, 100), (1, double.nan), (2, 120)],
      ).toJson();
      expect(jsonEncode(j), contains('[[0.0,100.0],[2.0,120.0]]'));
    });
  });

  group('non-finite values never strand state', () {
    test('a NaN reading is refused and changes nothing', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      final SavedReading bad = SavedReading(
        id: 'nan',
        time: now,
        watts: double.nan,
        irradiance: 500,
        skyFactor: 1,
        skyLabel: 'Camera live',
        tiltDeg: 30,
        azimuthDeg: 180,
        sunElevationDeg: 50,
        profileName: 'Roof',
      );
      await expectLater(
        c.read(readingsProvider.notifier).add(bad),
        throwsArgumentError,
      );
      expect(c.read(readingsProvider), isEmpty);
      expect(store.readJson(StoreKeys.readings), isNull);
    });

    test('a session with a NaN total is refused and changes nothing', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      await expectLater(
        c.read(sessionsProvider.notifier).add(session('s', wh: double.nan)),
        throwsArgumentError,
      );
      expect(c.read(sessionsProvider), isEmpty);
      expect(store.readJson(StoreKeys.sessions), isNull);
    });

    test(
      'an unencodable settings write leaves settings as they were',
      () async {
        final LocalStore store = await freshStore();
        final ProviderContainer c = launch(store);
        final AppSettings before = c.read(settingsProvider);
        await expectLater(
          c
              .read(settingsProvider.notifier)
              .update((AppSettings s) => s.copyWith(ambientC: double.nan)),
          throwsA(anything),
        );
        expect(c.read(settingsProvider).ambientC, before.ambientC);
      },
    );

    test('a NaN light-sensor value is dropped at the boundary', () {
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': double.nan}, now),
        isNull,
      );
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': double.infinity}, now),
        isNull,
      );
      expect(
        BrightnessSample.fromLux(<String, Object>{'lux': 1200.0}, now)!.lux,
        1200,
      );
    });
  });

  test('energy picks its unit after rounding, like power (BUG-4)', () {
    expect(Fmt.energy(99.97), '100 Wh');
    expect(Fmt.energy(999.7), '1.00 kWh');
    expect(Fmt.energy(12345), '12.35 kWh');
  });
}
