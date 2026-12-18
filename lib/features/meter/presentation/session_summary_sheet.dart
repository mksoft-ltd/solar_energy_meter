import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../sessions/domain/records.dart';
import '../../sessions/presentation/power_curve.dart';

/// Shown when a session stops: the user chooses to keep it or not.
/// Pops with the session to save, or null to discard.
class SessionSummarySheet extends StatefulWidget {
  const SessionSummarySheet({super.key, required this.session});
  final MeasurementSession session;

  @override
  State<SessionSummarySheet> createState() => _SessionSummarySheetState();
}

class _SessionSummarySheetState extends State<SessionSummarySheet> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _discard() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Discard this session?'),
        content: const Text('It will not be saved to History.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final MeasurementSession s = widget.session;
    final TextTheme t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpace.md,
          AppSpace.lg,
          AppSpace.md,
          AppSpace.md + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Session finished', style: t.titleLarge),
              const SizedBox(height: AppSpace.xs),
              Text(
                '${s.profileName} · ${Fmt.duration(s.endedAt.difference(s.startedAt))}',
                style: t.bodySmall,
              ),
              const SizedBox(height: AppSpace.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: <Widget>[
                  Stat(
                    label: 'Estimated energy',
                    value: Fmt.energy(s.wattHours),
                    crossAxisAlignment: CrossAxisAlignment.center,
                  ),
                  Stat(
                    label: 'Average',
                    value: Fmt.power(s.averageWatts),
                    crossAxisAlignment: CrossAxisAlignment.center,
                  ),
                  Stat(
                    label: 'Peak',
                    value: Fmt.power(s.peakWatts),
                    crossAxisAlignment: CrossAxisAlignment.center,
                  ),
                ],
              ),
              if (s.curve.length > 1) ...<Widget>[
                const SizedBox(height: AppSpace.md),
                SizedBox(height: 120, child: PowerCurve(points: s.curve)),
              ],
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: _note,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. back garden, by the shed',
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _discard,
                      child: const Text('Discard'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(s.copyWith(note: _note.text.trim())),
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
              const EstimateNote(
                text:
                    'Energy is an estimate from the model and your phone\'s sensors.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
