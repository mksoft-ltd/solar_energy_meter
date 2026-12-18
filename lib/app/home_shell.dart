import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/meter/data/recording_controller.dart';
import 'router.dart';

/// Bottom navigation between the four top-level screens.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const List<String> _tabs = <String>[
    Routes.meter,
    Routes.panels,
    Routes.history,
    Routes.settings,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int index = _tabs
        .indexWhere(location.startsWith)
        .clamp(0, _tabs.length - 1);
    final bool recording = ref.watch(
      recordingProvider.select((RecordingState? r) => r != null),
    );
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (int i) => context.go(_tabs[i]),
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: Badge(
              isLabelVisible: recording,
              label: const Text('REC'),
              child: const Icon(Icons.wb_sunny_outlined),
            ),
            selectedIcon: const Icon(Icons.wb_sunny),
            label: 'Meter',
          ),
          const NavigationDestination(
            icon: Icon(Icons.solar_power_outlined),
            selectedIcon: Icon(Icons.solar_power),
            label: 'Panels',
          ),
          const NavigationDestination(
            icon: Icon(Icons.history),
            label: 'History',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
