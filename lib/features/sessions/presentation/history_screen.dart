import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../data/records_controller.dart';
import '../domain/records.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            tabs: <Tab>[
              Tab(text: 'Sessions'),
              Tab(text: 'Readings'),
            ],
          ),
        ),
        body: const TabBarView(children: <Widget>[_Sessions(), _Readings()]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            icon,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpace.md),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _Sessions extends ConsumerWidget {
  const _Sessions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<MeasurementSession> list = ref.watch(sessionsProvider);
    if (list.isEmpty) {
      return const _Empty(
        icon: Icons.timer_outlined,
        text:
            'No sessions yet. Start one on the Meter to estimate the energy collected while you measure.',
      );
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int i) {
        final MeasurementSession s = list[i];
        return ListTile(
          leading: const Icon(Icons.bolt),
          title: Text(
            '${Fmt.energy(s.wattHours)} · ${Fmt.duration(s.endedAt.difference(s.startedAt))}',
          ),
          subtitle: Text(
            '${Fmt.dateTime(s.startedAt)} · ${s.profileName}${s.note.isEmpty ? '' : '\n${s.note}'}',
          ),
          isThreeLine: s.note.isNotEmpty,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('${Routes.session}/${s.id}'),
        );
      },
    );
  }
}

class _Readings extends ConsumerWidget {
  const _Readings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<SavedReading> list = ref.watch(readingsProvider);
    if (list.isEmpty) {
      return const _Empty(
        icon: Icons.bookmark_border,
        text:
            'No saved readings. Tap "Save reading" on the Meter to keep a snapshot of a spot or angle.',
      );
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int i) {
        final SavedReading r = list[i];
        return Dismissible(
          key: ValueKey<String>(r.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: context.palette.bad,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: AppSpace.lg),
            child: const Icon(Icons.delete_outline, color: Colors.white),
          ),
          onDismissed: (_) => ref.read(readingsProvider.notifier).delete(r.id),
          child: ListTile(
            leading: const Icon(Icons.bookmark_outline),
            title: Text(
              '≈ ${Fmt.power(r.watts)} · ${Fmt.irradiance(r.irradiance)}',
            ),
            subtitle: Text(
              '${Fmt.dateTime(r.time)} · ${r.profileName}\n'
              'Tilt ${Fmt.deg(r.tiltDeg)}, facing ${Fmt.azimuth(r.azimuthDeg)} · sky ${Fmt.percent(r.skyFactor)} (${r.skyLabel})',
            ),
            isThreeLine: true,
          ),
        );
      },
    );
  }
}
