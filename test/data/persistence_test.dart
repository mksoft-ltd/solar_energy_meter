// Everything the app keeps (settings, panels, sessions, readings) must survive
// a restart, and a damaged store must degrade to "missing", never to a crash
// at launch.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/panels/data/profiles_controller.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/sessions/data/records_controller.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/data/settings_controller.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';

void main() {
  DateTime now = DateTime.utc(2026, 6, 21, 12);

  /// A container on [store]; a second call is "the next launch".
  ProviderContainer launch(LocalStore store) {
    final ProviderContainer c = ProviderContainer(
      overrides: baseOverrides(store: store, clock: () => now),
    );
    addTearDown(c.dispose);
    return c;
  }

  MeasurementSession session(String id, {String note = ''}) =>
      MeasurementSession(
        id: id,
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 20)),
        profileName: 'Roof',
        ratedWatts: 4300,
        wattHours: 812.5,
        peakWatts: 3100,
        averageWatts: 2437.5,
        measuredSeconds: 1200,
        curve: const <(double, double)>[(0, 2000), (600, 3100), (1200, 2100)],
        note: note,
      );

  SavedReading reading(String id) => SavedReading(
    id: id,
    time: now,
    watts: 3310,
    irradiance: 905,
    skyFactor: 0.96,
    skyLabel: 'Light sensor live',
    tiltDeg: 35,
    azimuthDeg: 180,
    sunElevationDeg: 58,
    profileName: 'Roof',
  );

  group('settings', () {
    test('every field survives a restart', () async {
      final LocalStore store = await freshStore();
      const AppSettings s = AppSettings(
        onboarded: true,
        locationMode: LocationMode.manual,
        manualLat: -33.87,
        manualLon: 151.21,
        manualAltM: 58,
        skySource: SkySource.manual,
        manualSky: SkyCondition.partlyCloudy,
        panelFace: PanelFace.screen,
        planeSource: PlaneSource.saved,
        ambientC: 31.5,
        albedo: 0.8,
        manualDeclinationDeg: 12.5,
        calibrationGains: <BrightnessSensorKind, double>{
          BrightnessSensorKind.cameraFront: 1.7,
        },
        activeProfileId: 'p1',
      );
      await launch(store).read(settingsProvider.notifier).update((_) => s);
      final AppSettings r = launch(store).read(settingsProvider);
      expect(r.toJson(), s.toJson());
    });

    test('a corrupt or foreign settings blob falls back to defaults', () async {
      for (final String raw in <String>[
        'not json',
        '[1,2,3]',
        '{"locationMode":"satellite","manualSky":"snow","ambientC":"hot",'
            '"gains":{"lightSensor":-2,"cameraBack":0,"cameraFront":"x"},'
            '"activeProfileId":7,"onboarded":"yes"}',
      ]) {
        final LocalStore store = await freshStore(<String, Object>{
          StoreKeys.settings: raw,
        });
        final AppSettings s = launch(store).read(settingsProvider);
        expect(s.locationMode, LocationMode.gps, reason: raw);
        expect(s.manualSky, SkyCondition.clear, reason: raw);
        expect(s.ambientC, 20, reason: raw);
        expect(s.calibrationGains, isEmpty, reason: raw);
        expect(s.activeProfileId, isNull, reason: raw);
        expect(s.onboarded, isFalse, reason: raw);
      }
    });

    test('the active profile can be cleared (copyWith cannot)', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      await c.read(settingsProvider.notifier).setActiveProfile('p1');
      await c.read(settingsProvider.notifier).setActiveProfile(null);
      expect(launch(store).read(settingsProvider).activeProfileId, isNull);
    });

    test('calibration: set, persist, reset per sensor', () async {
      final LocalStore store = await freshStore();
      final SettingsController ctl = launch(
        store,
      ).read(settingsProvider.notifier);
      await ctl.setGain(BrightnessSensorKind.lightSensor, 2.5);
      await ctl.setGain(BrightnessSensorKind.cameraBack, 0.4);
      await ctl.setGain(BrightnessSensorKind.lightSensor, null);
      final AppSettings s = launch(store).read(settingsProvider);
      expect(s.gainFor(BrightnessSensorKind.lightSensor), 1);
      expect(s.gainFor(BrightnessSensorKind.cameraBack), 0.4);
    });
  });

  group('panel profiles', () {
    PanelProfile p(String id, {String name = 'Roof'}) => PanelProfile(
      id: id,
      name: name,
      spec: const PanelSpec(ratedWattsPerPanel: 430, panelCount: 10),
      orientation: const PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
    );

    test('the first profile becomes active; later ones do not', () async {
      final ProviderContainer c = launch(await freshStore());
      await c.read(profilesProvider.notifier).upsert(p('a'));
      await c.read(profilesProvider.notifier).upsert(p('b', name: 'Shed'));
      expect(c.read(settingsProvider).activeProfileId, 'a');
      expect(c.read(activeProfileProvider).id, 'a');
    });

    test('editing replaces in place and survives a restart', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      await c.read(profilesProvider.notifier).upsert(p('a'));
      await c.read(profilesProvider.notifier).upsert(p('a', name: 'Renamed'));
      final List<PanelProfile> after = launch(store).read(profilesProvider);
      expect(after, hasLength(1));
      expect(after.single.name, 'Renamed');
    });

    test('deleting the active profile activates the next; deleting the '
        'last falls back to the typical 400 W panel', () async {
      final ProviderContainer c = launch(await freshStore());
      await c.read(profilesProvider.notifier).upsert(p('a'));
      await c.read(profilesProvider.notifier).upsert(p('b'));
      await c.read(profilesProvider.notifier).delete('a');
      expect(c.read(settingsProvider).activeProfileId, 'b');
      await c.read(profilesProvider.notifier).delete('b');
      expect(c.read(settingsProvider).activeProfileId, isNull);
      expect(c.read(activeProfileProvider).id, PanelProfile.fallback.id);
    });

    test('an active id that no longer exists uses the first profile', () async {
      final LocalStore store = await freshStore();
      await store.writeJson(StoreKeys.profiles, <Object?>[p('a').toJson()]);
      await store.writeJson(
        StoreKeys.settings,
        const AppSettings(activeProfileId: 'gone').toJson(),
      );
      expect(launch(store).read(activeProfileProvider).id, 'a');
    });

    test('one damaged profile is dropped, the rest load', () async {
      final LocalStore store = await freshStore(<String, Object>{
        StoreKeys.profiles:
            '[{"id":"a","name":"Roof","spec":{"wp":430,"n":10}},'
            '{"id":42},"junk",null,'
            '{"id":"b","name":"Van","spec":{"wp":175},"orientation":{"tilt":"x"}}]',
      });
      final List<PanelProfile> list = launch(store).read(profilesProvider);
      expect(list.map((PanelProfile x) => x.id), <String>['a', 'b']);
      expect(list[1].orientation, isNull);
    });

    test('a profiles blob that is not a list loads as none', () async {
      final LocalStore store = await freshStore(<String, Object>{
        StoreKeys.profiles: '{"id":"a"}',
      });
      expect(launch(store).read(profilesProvider), isEmpty);
      expect(launch(store).read(activeProfileProvider), PanelProfile.fallback);
    });
  });

  group('sessions and readings', () {
    test('a session round-trips exactly, newest first', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      await c.read(sessionsProvider.notifier).add(session('s1'));
      now = now.add(const Duration(days: 1));
      await c.read(sessionsProvider.notifier).add(session('s2', note: 'shed'));
      final List<MeasurementSession> list = launch(store).read(sessionsProvider);
      expect(list.map((MeasurementSession s) => s.id), <String>['s2', 's1']);
      final MeasurementSession s = list.first;
      expect(s.note, 'shed');
      expect(s.wattHours, 812.5);
      expect(s.measuredSeconds, 1200);
      expect(s.curve, const <(double, double)>[
        (0, 2000),
        (600, 3100),
        (1200, 2100),
      ]);
      expect(s.endedAt.difference(s.startedAt), const Duration(minutes: 20));
    });

    test('notes can be edited and sessions deleted', () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      await c.read(sessionsProvider.notifier).add(session('s1'));
      await c.read(sessionsProvider.notifier).add(session('s2'));
      await c
          .read(sessionsProvider.notifier)
          .replace(session('s1', note: 'edited'));
      await c.read(sessionsProvider.notifier).delete('s2');
      final List<MeasurementSession> list = launch(store).read(sessionsProvider);
      expect(list.single.note, 'edited');
    });

    test('history is capped: 200 sessions, 500 readings, oldest dropped',
        () async {
      final LocalStore store = await freshStore();
      final ProviderContainer c = launch(store);
      for (int i = 0; i < 205; i++) {
        await c.read(sessionsProvider.notifier).add(session('s$i'));
      }
      for (int i = 0; i < 505; i++) {
        await c.read(readingsProvider.notifier).add(reading('r$i'));
      }
      final ProviderContainer next = launch(store);
      expect(next.read(sessionsProvider), hasLength(200));
      expect(next.read(sessionsProvider).first.id, 's204');
      expect(next.read(sessionsProvider).last.id, 's5');
      expect(next.read(readingsProvider), hasLength(500));
      expect(next.read(readingsProvider).last.id, 'r5');
    });

    test('a damaged session or reading is skipped, the others survive',
        () async {
      final LocalStore store = await freshStore(<String, Object>{
        StoreKeys.sessions:
            '[{"id":"bad-curve","start":0,"end":60000,"wh":5,"curve":[[0,1],[30,"x"]]},'
            '{"id":"no-energy","start":0,"end":1},'
            '{"start":0,"end":1,"wh":1},'
            '{"id":"good","start":0,"end":60000,"wh":5,"curve":[[0,1],[30,2]]}]',
        StoreKeys.readings:
            '[{"id":"r","t":0,"w":1,"g":2,"k":0.5,"tilt":1,"az":2,"elev":3},'
            '{"id":"broken","t":"yesterday"}]',
      });
      final ProviderContainer c = launch(store);
      // A non-numeric curve point drops that point, not the session (fix
      // round: this used to pin the whole-session drop noted in TEST_PLAN).
      expect(
        c.read(sessionsProvider).map((MeasurementSession s) => s.id),
        <String>['bad-curve', 'good'],
      );
      expect(
        c.read(sessionsProvider).first.curve,
        <(double, double)>[(0, 1)],
      );
      expect(c.read(readingsProvider).single.id, 'r');
    });

    test('a well-formed minimal session loads with sensible defaults', () {
      final MeasurementSession s = MeasurementSession.fromJson(
        <String, Object>{'id': 'm', 'start': 0, 'end': 60000, 'wh': 5},
      )!;
      expect(s.curve, isEmpty);
      expect(s.profileName, '');
      expect(s.peakWatts, 0);
    });

    test('a reading round-trips', () {
      final SavedReading r = SavedReading.fromJson(reading('r1').toJson())!;
      expect(r.watts, 3310);
      expect(r.skyLabel, 'Light sensor live');
      expect(r.time.isAtSameMomentAs(now), isTrue);
    });

    // BUG-1 consequence: a non-finite value (NaN sky factor from the
    // camera, see sky_factor_edges_test) reaches SavedReading; jsonEncode
    // then throws inside ReadingsController._save AFTER state was updated,
    // so this and every later reading is lost on restart.
    test(
      'a reading with a non-finite value does not stop later saves persisting',
      () async {
        final LocalStore store = await freshStore();
        final ProviderContainer c = launch(store);
        final SavedReading bad = SavedReading(
          id: 'nan',
          time: now,
          watts: double.nan,
          irradiance: double.nan,
          skyFactor: double.nan,
          skyLabel: 'Camera live',
          tiltDeg: 30,
          azimuthDeg: 180,
          sunElevationDeg: 50,
          profileName: 'Roof',
        );
        try {
          await c.read(readingsProvider.notifier).add(bad);
        } on Object {
          // Whatever the first save does, the next one must persist.
        }
        await c.read(readingsProvider.notifier).add(reading('good'));
        expect(
          launch(store).read(readingsProvider).map((SavedReading r) => r.id),
          contains('good'),
        );
      },
    );
  });
}
