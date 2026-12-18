import 'package:flutter/material.dart';

import 'common.dart';

/// A one-field number dialog. Pops the parsed value, or null on Cancel.
///
/// It owns its [TextEditingController] in [State] so the controller is
/// disposed when the dialog's route is removed, i.e. AFTER the exit
/// animation. Disposing it when `showDialog` returns (the old pattern)
/// leaves the still-animating TextField holding a dead controller.
class NumberEntryDialog extends StatefulWidget {
  const NumberEntryDialog({
    super.key,
    required this.title,
    this.initialText = '',
    this.suffix,
    this.signed = false,
    this.actionLabel = 'Save',
    this.validate,
  });

  final String title;
  final String initialText;
  final String? suffix;
  final bool signed;
  final String actionLabel;

  /// Returns an error to show (dialog stays open), or null to accept. When
  /// absent the parsed value is popped as is (null if unparseable).
  final String? Function(double? value)? validate;

  @override
  State<NumberEntryDialog> createState() => _NumberEntryDialogState();
}

class _NumberEntryDialogState extends State<NumberEntryDialog> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initialText,
  );
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final double? v = parseNum(_c.text);
    final String? error = widget.validate?.call(v);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      autofocus: true,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: widget.signed,
      ),
      decoration: InputDecoration(suffixText: widget.suffix, errorText: _error),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _submit, child: Text(widget.actionLabel)),
    ],
  );
}
