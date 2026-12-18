// Screen smoke tests with the screenshot-mode fakes (steady sensors, a
// fixed sunny midsummer lunchtime in Bristol).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_energy_meter/app/app.dart';
import 'package:solar_energy_meter/core/screenshot/screenshot_mode.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/review/review_prompter.dart';
import 'package:solar_energy_meter/features/settings/presentation/settings_screen.dart';

class FakeReviewer implements StoreReviewer {
  int listings = 0;
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<void> requestReview() async {}
  @override
  Future<void> openStoreListing() async => listings++;
}

void main() {
  late LocalStore store;
  final DateTime now = ScreenshotMode.startUtc.toLocal();

  // Prefs are prepared outside testWidgets: awaiting them inside the fake
  // async zone can hang.
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = LocalStore(await SharedPreferences.getInstance());
    await ScreenshotMode.seed(store, now);
  });

  Future<void> unmount(WidgetTester tester) async {
    // Disposing the scope cancels the meter timer and sensor streams.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the meter shows a live estimate with demo sensors', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          localStoreProvider.overrideWithValue(store),
          ...ScreenshotMode.overrides(() => now),
        ],
        retry: (int count, Object error) => null,
        child: const SolarApp(),
      ),
    );
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('ESTIMATED OUTPUT'), findsOneWidget);
    expect(find.textContaining('kW'), findsWidgets);
    expect(find.textContaining('W/m² on the panel'), findsOneWidget);
    expect(find.text('Light sensor live'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Settings has a "Rate the app" row that opens the store listing', (WidgetTester tester) async {
    final FakeReviewer reviewer = FakeReviewer();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          localStoreProvider.overrideWithValue(store),
          storeReviewerProvider.overrideWithValue(reviewer),
          ...ScreenshotMode.overrides(() => now),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Rate the app'), 200);
    await tester.tap(find.text('Rate the app'));
    await tester.pump();
    expect(reviewer.listings, 1);
    expect(find.text('Privacy policy'), findsOneWidget);
    await unmount(tester);
  });
}
