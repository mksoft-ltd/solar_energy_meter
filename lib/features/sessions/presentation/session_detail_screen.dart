import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../data/records_controller.dart';
import '../domain/records.dart';
import 'power_curve.dart';

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    MeasurementSession? s;
    for (final MeasurementSession x in ref.watch(sessionsProvider)) {
      if (x.id == sessionId) s = x;
    }
    if (s == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This session was deleted.')),
      );
    }
    final MeasurementSession session = s;
    final TextTheme t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Session'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final bool? ok = await showDialog<bool>(
                context: context,
                builder: (BuildContext c) => AlertDialog(
                  title: const Text('Delete this session?'),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              await ref.read(sessionsProvider.notifier).delete(session.id);
              if (context.mounted) context.pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.md),
        children: <Widget>[
          Text(Fmt.dateTime(session.startedAt), style: t.titleMedium),
          Text(session.profileName, style: t.bodyMedium),
          if (session.note.isNotEmpty) Text(session.note, style: t.bodySmall),
          const SizedBox(height: AppSpace.md),
          SectionCard(
            child: Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.md,
              children: <Widget>[
                Stat(
                  label: 'Estimated energy',
                  value: Fmt.energy(session.wattHours),
                ),
                Stat(label: 'Average', value: Fmt.power(session.averageWatts)),
                Stat(label: 'Peak', value: Fmt.power(session.peakWatts)),
                Stat(
                  label: 'Duration',
                  value: Fmt.duration(
                    session.endedAt.difference(session.startedAt),
                  ),
                ),
                Stat(
                  label: 'Time measured',
                  value: Fmt.duration(
                    Duration(seconds: session.measuredSeconds),
                  ),
                ),
                Stat(label: 'Array', value: Fmt.power(session.ratedWatts)),
              ],
            ),
          ),
          if (session.curve.length > 1) ...<Widget>[
            const SizedBox(height: AppSpace.md),
            SectionCard(
              title: 'Estimated power',
              child: SizedBox(
                height: 160,
                child: PowerCurve(points: session.curve),
              ),
            ),
          ],
          const EstimateNote(),
        ],
      ),
    );
  }
}
