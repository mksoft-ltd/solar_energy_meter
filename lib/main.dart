import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/screenshot/screenshot_mode.dart';
import 'core/storage/local_store.dart';
import 'features/review/review_prompter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  // Android 15+ draws edge-to-edge; opt in explicitly on older versions too.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final LocalStore store = LocalStore(prefs);
  final List<Override> overrides = <Override>[
    localStoreProvider.overrideWithValue(store),
  ];

  if (screenshotModeEnabled) {
    final DateTime Function() clock = ScreenshotMode.clock();
    await ScreenshotMode.seed(store, clock());
    overrides.addAll(ScreenshotMode.overrides(clock));
  }

  final ProviderContainer container = ProviderContainer(
    overrides: overrides,
    // Sensor and permission failures are states to show, not to retry.
    retry: (int count, Object error) => null,
  );
  if (!screenshotModeEnabled) {
    unawaited(container.read(reviewControllerProvider).recordLaunch());
  }

  runApp(
    UncontrolledProviderScope(container: container, child: const SolarApp()),
  );
}
