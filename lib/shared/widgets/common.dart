import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../features/sensors/presentation/sensor_providers.dart';

/// Keeps the phone's sensors running while this widget is on screen, and
/// only then: a route pushed over it (the day forecast, "How it works")
/// turns TickerMode off below it, which releases the hold so the camera and
/// compass stop. A recording session holds the sensors separately, so it
/// keeps measuring underneath.
class SensorHold extends ConsumerStatefulWidget {
  const SensorHold({super.key, required this.holder, required this.child});
  final String holder;
  final Widget child;

  @override
  ConsumerState<SensorHold> createState() => _SensorHoldState();
}

class _SensorHoldState extends ConsumerState<SensorHold> {
  late final SensorDemand _demand;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _demand = ref.read(sensorDemandProvider.notifier);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // TickerMode.valuesOf registers a dependency: this runs again when the route
    // is covered or uncovered.
    _hold(TickerMode.valuesOf(context).enabled);
  }

  void _hold(bool on) {
    if (on == _holding) return;
    _holding = on;
    final SensorDemand d = _demand;
    final String h = widget.holder;
    // Providers may not be modified while the tree is building.
    scheduleMicrotask(() => on ? d.acquire(h) : d.release(h));
  }

  @override
  void dispose() {
    _hold(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A titled card section.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding,
  });
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title!,
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Inline notice with an optional action.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.color,
  });
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color c = color ?? cs.primary;
    return Container(
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.sm,
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: c, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Label/value pair used in stat grids.
class Stat extends StatelessWidget {
  const Stat({
    super.key,
    required this.label,
    required this.value,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });
  final String label;
  final String value;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final TextAlign? align = crossAxisAlignment == CrossAxisAlignment.center
        ? TextAlign.center
        : null;
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          textAlign: align,
          style: t.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: align,
          style: t.titleMedium?.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// The standing reminder that every figure is an estimate.
class EstimateNote extends StatelessWidget {
  const EstimateNote({super.key, this.text});
  final String? text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Text(
        text ??
            'Estimates from a sun-position and clear-sky model, scaled by your phone\'s '
                'sensors. A phone is not a calibrated solar meter; real output can differ.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Parses a number typed with either decimal separator. Only finite values:
/// `double.tryParse` also accepts "NaN" and "Infinity", and NaN slips past
/// every `x < min || x > max` range check.
double? parseNum(String s) {
  final double? v = double.tryParse(s.trim().replaceAll(',', '.'));
  return v != null && v.isFinite ? v : null;
}
