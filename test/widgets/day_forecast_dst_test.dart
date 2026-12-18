// Day forecast stepping across a daylight-saving change.
//
// BUG-8: day_forecast_screen.dart:142 and :156 step `_day` (a LOCAL
// midnight) by `Duration(days: 1)`, i.e. exactly 24 h. Across a DST change
// local days are 23 or 25 h long, so in the UK "Previous day" from 30 March
// lands on 28 March 23:00 and shows "28 Mar" (29 March is skipped), and
// "Next day" from 25 October shows "25 Oct" twice. `_day == today` then stops
// matching too, so "Today," and the now-marker disappear after a round trip.
//
// The bug only exists in a time zone with DST. These tests detect that from
// the process's own zone and pass trivially elsewhere (e.g. CI in UTC). To
// see them fail on any machine:
//   TZ=Europe/London flutter test --run-skipped test/widgets/day_forecast_dst_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

bool dstBetween(DateTime a, DateTime b) => a.timeZoneOffset != b.timeZoneOffset;

void main() {
  late LocalStore store;
  setUp(() async => store = await freshStore());

  Future<AppHarness> openForecast(WidgetTester tester, DateTime localNoon) async {
    final AppHarness h = AppHarness(store: store, start: localNoon);
    await h.writeSettings(tester, const AppSettings(onboarded: true));
    await h.pump(tester);
    await h.tap(tester, find.text('Day forecast'));
    return h;
  }

  testWidgets(
    'stepping back over the spring change visits every date',
    (WidgetTester tester) async {
      final DateTime after = DateTime(2026, 3, 30, 12);
      final DateTime before = DateTime(2026, 3, 28, 12);
      if (!dstBetween(before, after)) return; // no DST here: nothing to show
      final AppHarness h = await openForecast(tester, after);
      expect(find.textContaining('Today, 30 Mar 2026'), findsOneWidget);
      await h.tap(tester, find.byTooltip('Previous day'));
      expect(find.text('29 Mar 2026'), findsOneWidget);
      await h.tap(tester, find.byTooltip('Next day'));
      expect(find.textContaining('Today, 30 Mar 2026'), findsOneWidget);
      await unmount(tester);
    },
    skip: true, // BUG-8: day_forecast_screen.dart:142/156 step a local date by 24 h
  );

  testWidgets(
    'stepping forward over the autumn change does not repeat a date',
    (WidgetTester tester) async {
      final DateTime before = DateTime(2026, 10, 24, 12);
      final DateTime after = DateTime(2026, 10, 26, 12);
      if (!dstBetween(before, after)) return;
      final AppHarness h = await openForecast(tester, DateTime(2026, 10, 25, 12));
      expect(find.textContaining('Today, 25 Oct 2026'), findsOneWidget);
      await h.tap(tester, find.byTooltip('Next day'));
      expect(find.text('26 Oct 2026'), findsOneWidget);
      await unmount(tester);
    },
    skip: true, // BUG-8: day_forecast_screen.dart:142/156 step a local date by 24 h
  );
}
