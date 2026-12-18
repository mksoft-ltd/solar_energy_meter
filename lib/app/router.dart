import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/forecast/presentation/day_forecast_screen.dart';
import '../features/meter/presentation/meter_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/panels/presentation/capture_angle_screen.dart';
import '../features/panels/presentation/panel_edit_screen.dart';
import '../features/panels/presentation/panels_screen.dart';
import '../features/sessions/presentation/history_screen.dart';
import '../features/sessions/presentation/session_detail_screen.dart';
import '../features/settings/data/settings_controller.dart';
import '../features/settings/presentation/calibration_screen.dart';
import '../features/settings/presentation/how_it_works_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'home_shell.dart';

abstract final class Routes {
  static const String onboarding = '/onboarding';
  static const String meter = '/meter';
  static const String panels = '/panels';
  static const String panelEdit = '/panels/edit';
  static const String capture = '/capture';
  static const String history = '/history';
  static const String session = '/history/session';
  static const String settings = '/settings';
  static const String calibration = '/settings/calibration';
  static const String howItWorks = '/how-it-works';
  static const String day = '/day';
}

final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
  final bool onboarded = ref.read(settingsProvider).onboarded;
  final GoRouter router = GoRouter(
    initialLocation: onboarded ? Routes.meter : Routes.onboarding,
    routes: <RouteBase>[
      GoRoute(
        path: Routes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      ShellRoute(
        builder: (BuildContext context, GoRouterState state, Widget child) =>
            HomeShell(location: state.uri.path, child: child),
        routes: <RouteBase>[
          GoRoute(
            path: Routes.meter,
            pageBuilder: (_, _) =>
                const NoTransitionPage<void>(child: MeterScreen()),
          ),
          GoRoute(
            path: Routes.panels,
            pageBuilder: (_, _) =>
                const NoTransitionPage<void>(child: PanelsScreen()),
          ),
          GoRoute(
            path: Routes.history,
            pageBuilder: (_, _) =>
                const NoTransitionPage<void>(child: HistoryScreen()),
          ),
          GoRoute(
            path: Routes.settings,
            pageBuilder: (_, _) =>
                const NoTransitionPage<void>(child: SettingsScreen()),
          ),
        ],
      ),
      GoRoute(
        path: Routes.panelEdit,
        builder: (_, GoRouterState s) =>
            PanelEditScreen(profileId: s.uri.queryParameters['id']),
      ),
      GoRoute(
        path: Routes.capture,
        builder: (_, _) => const CaptureAngleScreen(),
      ),
      GoRoute(
        path: '${Routes.session}/:id',
        builder: (_, GoRouterState s) =>
            SessionDetailScreen(sessionId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.calibration,
        builder: (_, _) => const CalibrationScreen(),
      ),
      GoRoute(
        path: Routes.howItWorks,
        builder: (_, _) => const HowItWorksScreen(),
      ),
      GoRoute(path: Routes.day, builder: (_, _) => const DayForecastScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
