import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

/// Result of [chooseGroup]: a group id, or [clear] for "no group".
class GroupChoice {
  const GroupChoice(this.id) : clear = false;
  const GroupChoice.none() : id = null, clear = true;

  final String? id;
  final bool clear;
}

/// Dialog listing the groups; returns null when dismissed.
Future<GroupChoice?> chooseGroup(
  BuildContext context, {
  String? current,
  String? exclude,
  Set<String> excludeIds = const {},
}) {
  final groups = [
    for (final g in Services.instance.groups.list())
      if (g.id != exclude && !excludeIds.contains(g.id)) g,
  ];
  return showTxDialog<GroupChoice>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Select group'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, const GroupChoice.none()),
          child: const Text('No group'),
        ),
        for (final g in groups)
          SimpleDialogOption(
            key: Key('group_${g.id}'),
            onPressed: () => Navigator.pop(context, GroupChoice(g.id)),
            child: Row(
              children: [
                Expanded(child: Text(g.name)),
                if (g.id == current) const Icon(Icons.check_rounded),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Generic single-choice dialog over `(id, label)` pairs. Returns the chosen
/// id, [none] for the "None" row, or null when dismissed.
Future<String?> chooseOne(
  BuildContext context, {
  required String title,
  required List<(String id, String label)> options,
  String? current,
  String emptyText = 'Nothing here yet.',
  bool allowNone = true,
}) {
  return showTxDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        if (allowNone)
          SimpleDialogOption(
            key: const Key('choiceNone'),
            onPressed: () => Navigator.pop(context, chooseNone),
            child: const Text('None'),
          ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(emptyText),
          ),
        for (final o in options)
          SimpleDialogOption(
            key: Key('choice_${o.$1}'),
            onPressed: () => Navigator.pop(context, o.$1),
            child: Row(
              children: [
                Expanded(child: Text(o.$2)),
                if (o.$1 == current) const Icon(Icons.check_rounded),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Value [chooseOne] returns for the "None" row.
const chooseNone = '';
