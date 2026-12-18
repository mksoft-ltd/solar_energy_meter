import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../features/meter/data/meter_controller.dart';
import '../features/sensors/data/sensor_source.dart';
import '../features/sensors/presentation/sensor_providers.dart';
import 'router.dart';

class SolarApp extends ConsumerStatefulWidget {
  const SolarApp({super.key});

  @override
  ConsumerState<SolarApp> createState() => _SolarAppState();
}

class _SolarAppState extends ConsumerState<SolarApp> {
  late final AppLifecycleListener _lifecycle;
  late final ProviderSubscription<Object?> _meterLive;

  @override
  void initState() {
    super.initState();
    // App lifetime: a session recorded on another tab must keep consuming
    // live sensor events (see keepMeterLive).
    _meterLive = keepMeterLive(
      ProviderScope.containerOf(context, listen: false),
    );
    _lifecycle = AppLifecycleListener(
      onStateChange: (AppLifecycleState s) {
        // "inactive" (a system sheet over the app) keeps measuring.
        final bool fg =
            s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
        ref.read(appForegroundProvider.notifier).set(fg);
        // Location may have been allowed in Settings while away.
        if (s == AppLifecycleState.resumed) {
          ref.read(locationProvider.notifier).refresh();
          // ...and so may the camera, from the banner's "Allow". iOS does
          // not restart the app when access is GRANTED, so re-read it.
          final SensorCapabilities? caps = ref.read(capabilitiesProvider).value;
          if (caps != null && caps.cameraBlocked) {
            ref.invalidate(capabilitiesProvider);
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _meterLive.close();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
