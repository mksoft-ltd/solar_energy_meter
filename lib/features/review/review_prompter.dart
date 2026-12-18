import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';

import '../../core/constants/app_constants.dart';
import '../../core/storage/local_store.dart';
import '../../core/utils/app_log.dart';
import '../meter/data/recording_controller.dart';

/// Moments when someone has just got real value from the app. The review
/// prompt is only ever asked for at one of these, never on launch, never
/// mid-measurement and never after an error.
enum ReviewMoment { sessionSaved }

/// The store's own review sheet (SKStoreReviewController / Play In-App
/// Review). No custom "do you like the app?" pre-prompt: both stores forbid
/// review gating, and the OS decides whether the sheet actually shows
/// (Apple caps it at 3 times a year).
abstract class StoreReviewer {
  Future<bool> isAvailable();
  Future<void> requestReview();
  Future<void> openStoreListing();
}

class NativeStoreReviewer implements StoreReviewer {
  const NativeStoreReviewer();

  @override
  Future<bool> isAvailable() async {
    try {
      return await InAppReview.instance.isAvailable();
    } on Object {
      return false;
    }
  }

  @override
  Future<void> requestReview() async {
    try {
      await InAppReview.instance.requestReview();
    } on Object catch (e) {
      appLog('review request failed: $e');
    }
  }

  @override
  Future<void> openStoreListing() => InAppReview.instance.openStoreListing(
    appStoreId: AppConstants.appStoreId,
  );
}

final Provider<StoreReviewer> storeReviewerProvider = Provider<StoreReviewer>(
  (Ref ref) => const NativeStoreReviewer(),
);

/// True while the OS reports no network path at all. Only read at a review
/// moment; nothing is sent.
final StreamProvider<bool> offlineProvider = StreamProvider<bool>((
  Ref ref,
) async* {
  final Connectivity c = ref.watch(connectivityProvider);
  bool off(List<ConnectivityResult> r) =>
      r.isEmpty ||
      r.every((ConnectivityResult x) => x == ConnectivityResult.none);
  try {
    yield off(await c.checkConnectivity());
  } on Object {
    yield true;
  }
  yield* c.onConnectivityChanged.map(off);
});

final Provider<Connectivity> connectivityProvider = Provider<Connectivity>(
  (Ref ref) => Connectivity(),
);

/// When asking is allowed. Pure, so the rules are unit-tested.
abstract final class ReviewPolicy {
  /// Used the app on at least this many separate launches...
  static const int minLaunches = 3;

  /// ...over at least this long since first use.
  static const Duration minAge = Duration(days: 2);

  /// Never ask again sooner than this.
  static const Duration cooldown = Duration(days: 120);

  /// Never ask more than this many times in total.
  static const int maxAsks = 3;

  static bool shouldAsk({
    required DateTime now,
    required DateTime? firstUse,
    required int launches,
    required DateTime? lastAsked,
    required int asks,
    required bool measuring,
    required bool offline,
  }) {
    // Never interrupt a measurement; the store sheet cannot submit offline.
    if (measuring || offline) return false;
    if (firstUse == null || now.difference(firstUse) < minAge) return false;
    if (launches < minLaunches) return false;
    if (asks >= maxAsks) return false;
    if (lastAsked != null && now.difference(lastAsked) < cooldown) return false;
    return true;
  }
}

/// Counts launches, and asks the store for a review at a good moment.
class ReviewController {
  ReviewController(this._ref);
  final Ref _ref;

  LocalStore get _store => _ref.read(localStoreProvider);
  DateTime _now() => _ref.read(clockProvider)();

  DateTime? _read(String key) {
    final int? ms = _store.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Call once per app launch.
  Future<void> recordLaunch() async {
    if (_store.getInt(StoreKeys.reviewFirstUse) == null) {
      await _store.setInt(
        StoreKeys.reviewFirstUse,
        _now().millisecondsSinceEpoch,
      );
    }
    await _store.setInt(
      StoreKeys.reviewLaunches,
      (_store.getInt(StoreKeys.reviewLaunches) ?? 0) + 1,
    );
  }

  Future<bool> _offline() async {
    // Riverpod pauses a provider nobody listens to, so hold a listener
    // while waiting for the first connectivity reading.
    final ProviderSubscription<AsyncValue<bool>> sub = _ref
        .listen<AsyncValue<bool>>(offlineProvider, (_, _) {});
    try {
      return await _ref
          .read(offlineProvider.future)
          .timeout(const Duration(seconds: 2));
    } on Object {
      return true; // Unknown: treat as offline and do not ask.
    } finally {
      sub.close();
    }
  }

  /// Two moments close together must not both pass the policy while the
  /// first is still awaiting connectivity.
  bool _inFlight = false;

  /// Returns whether the store sheet was requested.
  Future<bool> maybeAsk(ReviewMoment moment) async {
    if (_inFlight) return false;
    _inFlight = true;
    try {
      return await _maybeAsk(moment);
    } finally {
      _inFlight = false;
    }
  }

  Future<bool> _maybeAsk(ReviewMoment moment) async {
    final bool offline = await _offline();
    final bool ok = ReviewPolicy.shouldAsk(
      now: _now(),
      firstUse: _read(StoreKeys.reviewFirstUse),
      launches: _store.getInt(StoreKeys.reviewLaunches) ?? 0,
      lastAsked: _read(StoreKeys.reviewLastAsked),
      asks: _store.getInt(StoreKeys.reviewAsks) ?? 0,
      measuring: _ref.read(recordingProvider) != null,
      offline: offline,
    );
    if (!ok) return false;
    final StoreReviewer r = _ref.read(storeReviewerProvider);
    if (!await r.isAvailable()) return false;
    // Recorded before asking, so a crash or a slow sheet never re-asks.
    await _store.setInt(
      StoreKeys.reviewLastAsked,
      _now().millisecondsSinceEpoch,
    );
    await _store.setInt(
      StoreKeys.reviewAsks,
      (_store.getInt(StoreKeys.reviewAsks) ?? 0) + 1,
    );
    appLog('review requested at ${moment.name}');
    await r.requestReview();
    return true;
  }

  /// "Rate the app" in Settings: always opens the store page, no limits.
  Future<void> openStoreListing() =>
      _ref.read(storeReviewerProvider).openStoreListing();
}

final Provider<ReviewController> reviewControllerProvider =
    Provider<ReviewController>(ReviewController.new);
