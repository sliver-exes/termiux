import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';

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
  return showBDialog<GroupChoice>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Select group'),
      children: [
        SimpleDialogOption(
          key: const Key('groupNone'),
          onPressed: () => Navigator.pop(context, const GroupChoice.none()),
          child: _OptionRow('No group', selected: current == null),
        ),
        for (final g in groups)
          SimpleDialogOption(
            key: Key('group_${g.id}'),
            onPressed: () => Navigator.pop(context, GroupChoice(g.id)),
            child: _OptionRow(g.name, selected: g.id == current),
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
  return showBDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        if (allowNone)
          SimpleDialogOption(
            key: const Key('choiceNone'),
            onPressed: () => Navigator.pop(context, chooseNone),
            child: _OptionRow(
              'None',
              selected: current == null || current == chooseNone,
            ),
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
            child: _OptionRow(o.$2, selected: o.$1 == current),
          ),
      ],
    ),
  );
}

/// One dialog option: label plus a check mark, announced as a selected
/// member of a mutually exclusive group.
class _OptionRow extends StatelessWidget {
  const _OptionRow(this.label, {required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Row(
        children: [
          Expanded(child: Text(label)),
          if (selected) const ExcludeSemantics(child: Icon(Icons.check_rounded)),
        ],
      ),
    );
  }
}

/// Value [chooseOne] returns for the "None" row.
const chooseNone = '';
