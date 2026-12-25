import 'package:termiux/data/models/other_models.dart';

/// Ids of every group below [id], at any depth. Safe on a cyclic tree.
Set<String> descendantIds(Iterable<HostGroup> groups, String id) {
  final out = <String>{};
  final pending = [id];
  while (pending.isNotEmpty) {
    final parent = pending.removeLast();
    for (final g in groups) {
      if (g.parentId == parent && g.id != id && out.add(g.id)) {
        pending.add(g.id);
      }
    }
  }
  return out;
}

/// Groups that are their own ancestor. Two devices re-parenting groups in
/// opposite directions can produce this through sync.
Set<String> cyclicGroupIds(Iterable<HostGroup> groups) {
  final parents = {for (final g in groups) g.id: g.parentId};
  final out = <String>{};
  for (final start in parents.keys) {
    final seen = <String>{start};
    var next = parents[start];
    while (next != null && parents.containsKey(next)) {
      if (next == start) {
        out.add(start);
        break;
      }
      if (!seen.add(next)) {
        break;
      }
      next = parents[next];
    }
  }
  return out;
}
