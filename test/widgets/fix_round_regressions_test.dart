// Regressions added in the stage-3 fix round, for paths the QA suite did not
// pin: the fractional panel count note, and the Cancel / calibration paths of
// BUG-6 (the QA test covers Save on air temperature only).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/panels/presentation/panel_edit_screen.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late LocalStore store;
  const AppSettings onboarded = AppSettings(onboarded: true);

  setUpAll(loadRealFonts);
  setUp(() async => store = await freshStore());

  Future<AppHarness> boot(WidgetTester tester) async {
    final AppHarness h = AppHarness(store: store);
    await h.writeSettings(tester, onboarded);
    await h.pump(tester);
    return h;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('a fractional panel count is refused, not rounded', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await boot(tester);
    await h.tab(tester, Icons.solar_power_outlined);
    await h.tap(tester, find.text('Add panel'));
    Future<void> save() =>
        h.tap(tester, find.widgetWithText(FilledButton, 'Save'));

    await tester.enterText(field('Rated power per panel'), '400');
    await tester.enterText(field('Panels'), '2.5');
    await save();
    expect(find.text('Whole panels only'), findsOneWidget);
    expect(find.byType(PanelEditScreen), findsOneWidget, reason: 'stays open');
    expect(store.readJson(StoreKeys.profiles), isNull, reason: 'nothing saved');

    await tester.enterText(field('Panels'), '3');
    await save();
    expect(find.byType(PanelEditScreen), findsNothing);
    final PanelProfile p = PanelProfile.fromJson(
      (store.readJson(StoreKeys.profiles)! as List<Object?>).single,
    )!;
    expect(p.spec.panelCount, 3);
    await unmount(tester);
  });

  for (final String title in <String>[
    'Air temperature',
    'Magnetic declination',
  ]) {
    testWidgets('cancelling the $title dialog closes it cleanly', (
      WidgetTester tester,
    ) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.settings_outlined);
      await tester.scrollUntilVisible(find.text(title), 200);
      await h.tap(tester, find.text(title));
      await tester.enterText(find.byType(TextField), '12');
      await h.tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(store.readJson(StoreKeys.settings), onboarded.toJson());
      await unmount(tester);
    });
  }

  testWidgets('the calibration reference dialog closes cleanly', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await boot(tester);
    await h.tab(tester, Icons.settings_outlined);
    await h.tap(tester, find.text('Calibrate brightness sensor'));
    for (int i = 0; i < 12; i++) {
      h.sensors.emitBrightness(
        luxFor(0.5, clearOnFlat(h.clock.now), h.clock.now),
      );
      await h.steps(tester, const Duration(milliseconds: 250));
    }
    await tester.scrollUntilVisible(find.text('Enter a reference W/m²'), 200);
    await h.tap(tester, find.text('Enter a reference W/m²'));
    expect(find.text('Reference reading'), findsOneWidget);
    await h.tap(tester, find.widgetWithText(TextButton, 'Cancel'));
    await h.steps(tester, const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    await unmount(tester);
  });
}
