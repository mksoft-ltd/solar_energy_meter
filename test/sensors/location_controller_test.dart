// LocationController: the permission flow and what the meter is left with in
// each state. A missing location means no sun position at all, so every
// failure path must either keep a usable fix or say clearly why there is none.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/settings/data/settings_controller.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';

import '../helpers/fakes.dart';

void main() {
  final DateTime now = midsummerNoon;

  Future<(ProviderContainer, FakeLocation, LocalStore)> make({
    FakeLocation? location,
    AppSettings settings = const AppSettings(onboarded: true),
    Map<String, Object> prefs = const <String, Object>{},
  }) async {
    final LocalStore store = await freshStore(prefs);
    await store.writeJson(StoreKeys.settings, settings.toJson());
    final FakeLocation loc = location ?? FakeLocation(fix: bristol(now));
    final ProviderContainer c = ProviderContainer(
      overrides: baseOverrides(store: store, clock: () => now, location: loc),
      retry: (int count, Object error) => null,
    );
    addTearDown(c.dispose);
    c.listen(locationProvider, (_, _) {});
    await pumpEventQueue();
    return (c, loc, store);
  }

  test('before onboarding nothing asks for location (no surprise prompt)',
      () async {
    final (ProviderContainer c, FakeLocation loc, _) = await make(
      settings: const AppSettings(),
    );
    expect(loc.permissionChecks, 0);
    expect(loc.requests, 0);
    expect(c.read(locationProvider).status, LocationStatus.locating);
  });

  test('granted: a fix, saved so the next launch starts instantly', () async {
    final (ProviderContainer c, FakeLocation loc, LocalStore store) =
        await make();
    final LocationInfo info = c.read(locationProvider);
    expect(info.status, LocationStatus.ok);
    expect(info.fix!.lat, closeTo(51.4545, 1e-9));
    expect(loc.requests, 0, reason: 'refresh only checks, never prompts');
    expect(GeoFix.fromJson(store.readJson(StoreKeys.lastFix))!.lon,
        closeTo(-2.5879, 1e-9));
  });

  test('never asked yet: "needs permission", and Allow prompts once', () async {
    final FakeLocation loc = FakeLocation(
      state: LocationPermissionState.notDetermined,
      afterRequest: LocationPermissionState.granted,
      fix: bristol(now),
    );
    final (ProviderContainer c, _, _) = await make(location: loc);
    expect(c.read(locationProvider).status, LocationStatus.needsPermission);
    expect(c.read(locationProvider).fix, isNull);
    await c.read(locationProvider.notifier).request();
    expect(loc.requests, 1);
    expect(c.read(locationProvider).status, LocationStatus.ok);
  });

  for (final (LocationPermissionState p, LocationStatus s)
      in <(LocationPermissionState, LocationStatus)>[
        (LocationPermissionState.denied, LocationStatus.denied),
        (LocationPermissionState.deniedForever, LocationStatus.denied),
        (LocationPermissionState.serviceOff, LocationStatus.serviceOff),
      ]) {
    test('${p.name} with no saved fix: ${s.name}, no position', () async {
      final (ProviderContainer c, FakeLocation loc, _) = await make(
        location: FakeLocation(state: p),
      );
      expect(c.read(locationProvider).status, s);
      expect(c.read(locationProvider).fix, isNull);
      expect(loc.fixes, 0, reason: 'no GPS request without permission');
    });
  }

  test('denied after an earlier fix: the saved fix keeps the meter working',
      () async {
    final (ProviderContainer c, _, _) = await make(
      location: FakeLocation(state: LocationPermissionState.denied),
      prefs: <String, Object>{
        StoreKeys.lastFix: '{"lat":-33.87,"lon":151.21,"alt":30,"t":1}',
      },
    );
    final LocationInfo info = c.read(locationProvider);
    expect(info.status, LocationStatus.denied);
    expect(info.fix!.lat, -33.87);
    expect(info.cached, isTrue);
  });

  test('GPS times out: "failed", the previous fix is kept', () async {
    final (ProviderContainer c, _, _) = await make(
      location: FakeLocation(),
      prefs: <String, Object>{
        StoreKeys.lastFix: '{"lat":10,"lon":20,"alt":0,"t":1}',
      },
    );
    final LocationInfo info = c.read(locationProvider);
    expect(info.status, LocationStatus.failed);
    expect(info.fix!.lat, 10);
  });

  test('a corrupt saved fix is ignored, not a crash', () async {
    final (ProviderContainer c, _, _) = await make(
      location: FakeLocation(state: LocationPermissionState.denied),
      prefs: <String, Object>{StoreKeys.lastFix: '{"lat":"north"}'},
    );
    expect(c.read(locationProvider).fix, isNull);
    final (ProviderContainer c2, _, _) = await make(
      location: FakeLocation(state: LocationPermissionState.denied),
      prefs: <String, Object>{StoreKeys.lastFix: 'not json at all'},
    );
    expect(c2.read(locationProvider).fix, isNull);
  });

  test('manual location: used as is, GPS never touched', () async {
    final (ProviderContainer c, FakeLocation loc, _) = await make(
      settings: const AppSettings(
        onboarded: true,
        locationMode: LocationMode.manual,
        manualLat: -41.29,
        manualLon: 174.78,
        manualAltM: 40,
      ),
    );
    final LocationInfo info = c.read(locationProvider);
    expect(info.status, LocationStatus.manual);
    expect(info.fix!.lat, -41.29);
    expect(info.fix!.altM, 40);
    expect(loc.permissionChecks + loc.fixes, 0);
  });

  test('manual chosen but not filled in: "manual missing", no fix', () async {
    final (ProviderContainer c, _, _) = await make(
      settings: const AppSettings(
        onboarded: true,
        locationMode: LocationMode.manual,
      ),
    );
    expect(c.read(locationProvider).status, LocationStatus.manualMissing);
    expect(c.read(locationProvider).fix, isNull);
  });

  test('switching to manual while a GPS fix is pending: manual wins', () async {
    final FakeLocation loc = FakeLocation(fix: bristol(now));
    final (ProviderContainer c, _, _) = await make(location: loc);
    loc.fixGate = Completer<void>();
    final Future<void> inflight = c.read(locationProvider.notifier).request();
    await pumpEventQueue(); // permission granted, waiting on the GPS
    expect(c.read(locationProvider).status, LocationStatus.locating);
    await c
        .read(settingsProvider.notifier)
        .setManualLocation(-41.29, 174.78, 0);
    loc.fixGate!.complete(); // the GPS answers late
    await inflight;
    await pumpEventQueue();
    expect(c.read(locationProvider).status, LocationStatus.manual);
    expect(c.read(locationProvider).fix!.lat, -41.29);
  });

  // BUG-5: LocationController.build() watches the WHOLE settings object, so
  // any settings change (switching "Aim the back"/"Lay on panel", the plane
  // source, the sky condition, air temperature…) rebuilds it, resets the
  // status to "locating" and fires a fresh GPS request (20 s timeout). The
  // meter's segmented buttons write settings on every tap.
  test(
    'changing an unrelated setting does not start a new GPS fix',
    () async {
      final (ProviderContainer c, FakeLocation loc, _) = await make();
      final int before = loc.fixes;
      await c
          .read(settingsProvider.notifier)
          .update((AppSettings s) => s.copyWith(panelFace: PanelFace.screen));
      await pumpEventQueue();
      expect(loc.fixes, before);
      expect(c.read(locationProvider).status, LocationStatus.ok);
    },
    skip:
        'BUG-5: sensor_providers.dart:144 ref.watch(settingsProvider) '
        're-runs location on every settings write',
  );
}
