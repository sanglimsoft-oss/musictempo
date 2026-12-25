import 'package:flutter/material.dart';

import '../../core/strings.dart';

/// Asks for a short name; null if cancelled or left empty.
Future<String?> askName(BuildContext context, String initial) async {
  final result = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(initial),
  );
  final name = result?.trim() ?? '';
  return name.isEmpty ? null : name;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.initial);

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('Name', '이름')),
    scrollable: true,
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: 60,
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.t('Cancel', '취소')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _text.text),
        child: Text(context.t('Save', '저장')),
      ),
    ],
  );
}
