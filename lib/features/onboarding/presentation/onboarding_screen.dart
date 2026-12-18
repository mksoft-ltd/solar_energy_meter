import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../sensors/presentation/sensor_providers.dart';
import '../../settings/data/settings_controller.dart';
import '../../settings/domain/app_settings.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pages = PageController();
  int _page = 0;
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref
        .read(settingsProvider.notifier)
        .update((AppSettings s) => s.copyWith(onboarded: true));
    await ref.read(locationProvider.notifier).request();
    if (mounted) context.go(Routes.meter);
  }

  @override
  Widget build(BuildContext context) {
    final bool ios = defaultTargetPlatform == TargetPlatform.iOS;
    final List<_PageData> pages = <_PageData>[
      const _PageData(
        icon: Icons.wb_sunny_outlined,
        title: 'How much sun does this spot get?',
        body:
            'Point your phone the way a solar panel would face, or lay it on a panel. '
            'Solar Energy Meter estimates the sunlight on that surface and what your panels '
            'would produce from it, live, as you move around.',
      ),
      const _PageData(
        icon: Icons.science_outlined,
        title: 'An honest estimate',
        body:
            'The app works out where the sun is and how strong a clear sky would be, then '
            'scales that by how bright your phone\'s sensor says it is. A phone is not a '
            'calibrated solar meter: treat readings as a guide for comparing spots and angles.',
      ),
      _PageData(
        icon: Icons.privacy_tip_outlined,
        title: 'What it uses',
        body:
            'Your approximate location, to find the sun. '
            '${ios ? 'The camera\'s exposure settings, to judge sky brightness: no photos are taken or kept. ' : 'The light sensor, to judge sky brightness. '}'
            'Motion and compass sensors, for the angle. Everything stays on your phone. '
            'No account, no tracking, no ads.',
      ),
    ];
    final bool last = _page == pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (int i) => setState(() => _page = i),
                children: <Widget>[
                  for (final _PageData p in pages) _Page(data: p),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                for (int i = 0; i < pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.all(4),
                    width: i == _page ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : last
                        ? _finish
                        : () => _pages.nextPage(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                    // Apple 5.1.1(iv): the screen before a permission
                    // prompt says "Continue" and always leads to it; the
                    // user decides in the system dialog (and can type a
                    // location in Settings if they decline).
                    child: Text(last ? 'Continue' : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageData {
  const _PageData({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;
}

class _Page extends StatelessWidget {
  const _Page({required this.data});
  final _PageData data;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: <Widget>[
          const SizedBox(height: AppSpace.xl),
          Icon(
            data.icon,
            size: 88,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: AppSpace.lg),
          Text(
            data.title,
            textAlign: TextAlign.center,
            style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpace.md),
          Text(data.body, textAlign: TextAlign.center, style: t.bodyLarge),
        ],
      ),
    );
  }
}
