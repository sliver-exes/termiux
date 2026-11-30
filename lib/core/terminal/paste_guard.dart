import 'package:flutter/material.dart';

/// What the user chose in the multi-line paste sheet.
enum PasteChoice { paste, withoutEnter }

const _bracketStart = '\x1b[200~';

/// True when [data] is a paste whose line breaks would run commands at once.
/// Single characters (a typed Enter) and bracketed pastes (the shell treats
/// those as text, nothing runs) are not risky.
bool isRiskyPaste(String data) {
  if (data.runes.length < 2 || data.startsWith(_bracketStart)) return false;
  return data.contains('\r') || data.contains('\n');
}

/// [data] with every line break run turned into one space and no trailing
/// space, so nothing executes until the user presses Enter.
String pasteWithoutEnter(String data) =>
    data.replaceAll(RegExp(r'[\r\n]+'), ' ').trimRight();

/// One-line sheet "Paste / Paste without Enter / Cancel". Null on cancel.
Future<PasteChoice?> confirmMultiLinePaste(BuildContext context, String data) {
  final lines = data.split(RegExp(r'\r\n|\r|\n')).where((l) => l.isNotEmpty);
  return showDialog<PasteChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('pasteConfirm'),
      title: const Text('Paste multiple lines?'),
      content: Text(
        'The text has ${lines.length} line${lines.length == 1 ? '' : 's'}. '
        'Each line runs as soon as it is pasted.',
      ),
      actions: [
        TextButton(
          key: const Key('pasteCancel'),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('pasteWithoutEnter'),
          onPressed: () => Navigator.pop(ctx, PasteChoice.withoutEnter),
          child: const Text('Paste without Enter'),
        ),
        TextButton(
          key: const Key('pasteAll'),
          onPressed: () => Navigator.pop(ctx, PasteChoice.paste),
          child: const Text('Paste'),
        ),
      ],
    ),
  );
}
