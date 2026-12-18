// A ProviderContainer wired like the running app (fake sensors, GPS, clock;
// the app-lifetime meter subscription SolarApp holds), under fake time.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';

import 'fakes.dart';

/// One container, fake time, a clock that follows fake time plus [skew].
class Rig {
  Rig(
    this.async,
    this.store, {
    DateTime? start,
    FakeSensors? sensors,
    FakeLocation? location,
    Duration Function()? monotonic,
  }) : start = start ?? midsummerNoon,
       sensors = sensors ?? FakeSensors(),
       location = location ?? FakeLocation() {
    this.location.fix ??= bristol(this.start);
    c = ProviderContainer(
      overrides: baseOverrides(
        store: store,
        clock: now,
        sensors: this.sensors,
        location: this.location,
        monotonic: monotonic,
      ),
      retry: (int count, Object error) => null,
    );
    // What SolarApp does for the app's lifetime.
    _appLifetime = keepMeterLive(c);
  }

  final FakeAsync async;
  final LocalStore store;
  final DateTime start;
  final FakeSensors sensors;
  final FakeLocation location;
  late final ProviderContainer c;
  late final ProviderSubscription<Object?> _appLifetime;

  /// Wall-clock offset, to simulate the user (or NTP) changing the time.
  Duration skew = Duration.zero;

  DateTime now() => start.add(async.elapsed).add(skew);

  ProviderSubscription<MeterReading>? _meter;

  /// Opens the meter the way the Meter screen does: listen + hold sensors.
  void openMeter() {
    _meter = c.listen<MeterReading>(meterProvider, (_, _) {});
    c.read(sensorDemandProvider.notifier).acquire('meter');
    settle();
  }

  void closeMeter() {
    c.read(sensorDemandProvider.notifier).release('meter');
    _meter?.close();
    _meter = null;
    settle();
  }

  void settle([Duration d = const Duration(milliseconds: 600)]) =>
      async.elapse(d);

  MeterReading get reading => c.read(meterProvider);

  void dispose() {
    _meter?.close();
    _appLifetime.close();
    c.dispose();
    async.flushMicrotasks();
  }
}
