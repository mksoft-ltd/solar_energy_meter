// In-app review prompt: when it may ask, and that it never interrupts a
// measurement or asks offline.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/recording_controller.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/review/review_prompter.dart';

class FakeReviewer implements StoreReviewer {
  int asked = 0;
  int listings = 0;
  bool available = true;

  /// Runs inside requestReview(): what was persisted when the OS was asked.
  void Function()? onRequest;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<void> requestReview() async {
    onRequest?.call();
    asked++;
  }
  @override
  Future<void> openStoreListing() async => listings++;
}

void main() {
  final DateTime now = DateTime(2026, 12, 18, 12);

  group('ReviewPolicy', () {
    bool ask({
      DateTime? firstUse,
      int launches = 5,
      DateTime? lastAsked,
      int asks = 0,
      bool measuring = false,
      bool offline = false,
    }) => ReviewPolicy.shouldAsk(
      now: now,
      firstUse: firstUse ?? now.subtract(const Duration(days: 10)),
      launches: launches,
      lastAsked: lastAsked,
      asks: asks,
      measuring: measuring,
      offline: offline,
    );

    test(
      'an established user at a good moment is asked',
      () => expect(ask(), isTrue),
    );
    test('never mid-measurement', () => expect(ask(measuring: true), isFalse));
    test('never offline', () => expect(ask(offline: true), isFalse));
    test(
      'not in the first days',
      () => expect(
        ask(firstUse: now.subtract(const Duration(hours: 30))),
        isFalse,
      ),
    );
    test(
      'exactly two days is old enough',
      () =>
          expect(ask(firstUse: now.subtract(const Duration(days: 2))), isTrue),
    );
    test('not before a few launches', () {
      expect(ask(launches: 2), isFalse);
      expect(ask(launches: 3), isTrue);
    });
    test('cooldown between asks', () {
      expect(
        ask(lastAsked: now.subtract(const Duration(days: 30)), asks: 1),
        isFalse,
      );
      expect(
        ask(lastAsked: now.subtract(const Duration(days: 121)), asks: 1),
        isTrue,
      );
    });
    test('at most 3 asks ever', () {
      expect(ask(asks: 2), isTrue);
      expect(ask(asks: 3), isFalse);
    });
  });

  group('ReviewController', () {
    Future<(ProviderContainer, FakeReviewer)> make({
      Map<String, Object> prefs = const <String, Object>{},
      bool offline = false,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final SharedPreferences sp = await SharedPreferences.getInstance();
      final FakeReviewer r = FakeReviewer();
      final ProviderContainer c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(LocalStore(sp)),
          storeReviewerProvider.overrideWithValue(r),
          clockProvider.overrideWithValue(() => now),
          offlineProvider.overrideWith(
            (Ref ref) => Stream<bool>.value(offline),
          ),
        ],
      );
      addTearDown(c.dispose);
      return (c, r);
    }

    final Map<String, Object> established = <String, Object>{
      StoreKeys.reviewFirstUse: now
          .subtract(const Duration(days: 5))
          .millisecondsSinceEpoch,
      StoreKeys.reviewLaunches: 4,
    };

    test('records first use once and counts launches', () async {
      final (ProviderContainer c, _) = await make();
      final ReviewController ctl = c.read(reviewControllerProvider);
      await ctl.recordLaunch();
      await ctl.recordLaunch();
      final LocalStore s = c.read(localStoreProvider);
      expect(s.getInt(StoreKeys.reviewLaunches), 2);
      expect(s.getInt(StoreKeys.reviewFirstUse), now.millisecondsSinceEpoch);
    });

    test('asks once, records the ask, then the cooldown holds', () async {
      final (ProviderContainer c, FakeReviewer r) = await make(
        prefs: established,
      );
      final ReviewController ctl = c.read(reviewControllerProvider);
      expect(await ctl.maybeAsk(ReviewMoment.sessionSaved), isTrue);
      expect(await ctl.maybeAsk(ReviewMoment.sessionSaved), isFalse);
      expect(r.asked, 1);
      final LocalStore s = c.read(localStoreProvider);
      expect(s.getInt(StoreKeys.reviewAsks), 1);
      expect(s.getInt(StoreKeys.reviewLastAsked), now.millisecondsSinceEpoch);
    });

    // Monetisation audit note: the write-before-ask order was proven by
    // reading only. If the sheet crashes the app or never returns, the ask
    // must already be on disk so it is never repeated.
    test('the ask is recorded BEFORE the store API is called', () async {
      final (ProviderContainer c, FakeReviewer r) = await make(
        prefs: established,
      );
      final LocalStore s = c.read(localStoreProvider);
      int? asksSeen;
      int? lastAskedSeen;
      r.onRequest = () {
        asksSeen = s.getInt(StoreKeys.reviewAsks);
        lastAskedSeen = s.getInt(StoreKeys.reviewLastAsked);
      };
      expect(
        await c.read(reviewControllerProvider).maybeAsk(ReviewMoment.sessionSaved),
        isTrue,
      );
      expect(asksSeen, 1);
      expect(lastAskedSeen, now.millisecondsSinceEpoch);
    });

    test('two moments at once ask only once', () async {
      final (ProviderContainer c, FakeReviewer r) = await make(
        prefs: established,
      );
      final ReviewController ctl = c.read(reviewControllerProvider);
      final List<bool> got = await Future.wait(<Future<bool>>[
        ctl.maybeAsk(ReviewMoment.sessionSaved),
        ctl.maybeAsk(ReviewMoment.sessionSaved),
      ]);
      expect(got.where((bool b) => b), hasLength(1));
      expect(r.asked, 1);
    });

    test('a brand-new user is not asked', () async {
      final (ProviderContainer c, FakeReviewer r) = await make();
      await c.read(reviewControllerProvider).recordLaunch();
      expect(
        await c
            .read(reviewControllerProvider)
            .maybeAsk(ReviewMoment.sessionSaved),
        isFalse,
      );
      expect(r.asked, 0);
    });

    test('too few launches: not asked', () async {
      final (ProviderContainer c, FakeReviewer r) = await make(
        prefs: <String, Object>{
          StoreKeys.reviewFirstUse: now
              .subtract(const Duration(days: 30))
              .millisecondsSinceEpoch,
          StoreKeys.reviewLaunches: 2,
        },
      );
      expect(
        await c
            .read(reviewControllerProvider)
            .maybeAsk(ReviewMoment.sessionSaved),
        isFalse,
      );
      expect(r.asked, 0);
    });

    test('cap reached: never asked again', () async {
      final (ProviderContainer c, FakeReviewer r) = await make(
        prefs: <String, Object>{
          ...established,
          StoreKeys.reviewAsks: 3,
          StoreKeys.reviewLastAsked: now
              .subtract(const Duration(days: 400))
              .millisecondsSinceEpoch,
        },
      );
      expect(
        await c
            .read(reviewControllerProvider)
            .maybeAsk(ReviewMoment.sessionSaved),
        isFalse,
      );
      expect(r.asked, 0);
    });

    test(
      'not offline, not while recording, not when the store sheet is unavailable',
      () async {
        final (ProviderContainer c1, FakeReviewer r1) = await make(
          prefs: established,
          offline: true,
        );
        expect(
          await c1
              .read(reviewControllerProvider)
              .maybeAsk(ReviewMoment.sessionSaved),
          isFalse,
        );

        final (ProviderContainer c2, FakeReviewer r2) = await make(
          prefs: established,
        );
        c2.read(recordingProvider.notifier).start(PanelProfile.fallback);
        expect(
          await c2
              .read(reviewControllerProvider)
              .maybeAsk(ReviewMoment.sessionSaved),
          isFalse,
        );

        final (ProviderContainer c3, FakeReviewer r3) = await make(
          prefs: established,
        );
        r3.available = false;
        expect(
          await c3
              .read(reviewControllerProvider)
              .maybeAsk(ReviewMoment.sessionSaved),
          isFalse,
        );

        expect(r1.asked + r2.asked + r3.asked, 0);
        expect(
          c3.read(localStoreProvider).getInt(StoreKeys.reviewAsks),
          isNull,
          reason: 'no ask recorded',
        );
      },
    );

    test('"Rate the app" always opens the store page', () async {
      final (ProviderContainer c, FakeReviewer r) = await make();
      await c.read(reviewControllerProvider).openStoreListing();
      expect(r.listings, 1);
    });
  });
}
