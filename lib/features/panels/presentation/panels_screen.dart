import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../settings/data/settings_controller.dart';
import '../data/profiles_controller.dart';
import '../domain/panel_profile.dart';

class PanelsScreen extends ConsumerWidget {
  const PanelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<PanelProfile> list = ref.watch(profilesProvider);
    final String activeId = ref.watch(activeProfileProvider).id;
    return Scaffold(
      appBar: AppBar(title: const Text('Panels')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.panelEdit),
        icon: const Icon(Icons.add),
        label: const Text('Add panel'),
      ),
      body: list.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(AppSpace.lg),
              children: <Widget>[
                Icon(
                  Icons.solar_power_outlined,
                  size: 56,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: AppSpace.md),
                Text(
                  'Add your panel\'s spec',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpace.sm),
                const Text(
                  'Until then the meter uses a typical 400 W panel. You\'ll find the rated power (Wp or Pmax) '
                  'on the label on the back of the panel or on its datasheet.',
                  textAlign: TextAlign.center,
                ),
              ],
            )
          : RadioGroup<String>(
              groupValue: activeId,
              onChanged: (String? id) =>
                  ref.read(settingsProvider.notifier).setActiveProfile(id),
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (BuildContext context, int i) {
                  final PanelProfile p = list[i];
                  final String angle = p.orientation == null
                      ? 'No saved angle'
                      : 'Tilt ${Fmt.deg(p.orientation!.tiltDeg)}, facing ${Fmt.azimuth(p.orientation!.azimuthDeg)}';
                  return ListTile(
                    leading: Radio<String>(value: p.id),
                    title: Text(p.name),
                    subtitle: Text('${p.summary}\n$angle'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => context.push(
                      '${Routes.panelEdit}?id=${Uri.encodeComponent(p.id)}',
                    ),
                  );
                },
              ),
            ),
    );
  }
}
