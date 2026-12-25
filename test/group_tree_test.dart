import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/core/group_tree.dart';
import 'package:termiux/data/models/other_models.dart';

HostGroup g(String id, [String? parent]) =>
    HostGroup(id: id, name: id, parentId: parent);

void main() {
  test('descendantIds walks every level', () {
    final groups = [g('a'), g('b', 'a'), g('c', 'b'), g('d')];
    expect(descendantIds(groups, 'a'), {'b', 'c'});
    expect(descendantIds(groups, 'd'), isEmpty);
  });

  test('descendantIds survives a cycle and leaves out the group itself', () {
    final groups = [g('a', 'b'), g('b', 'a')];
    expect(descendantIds(groups, 'a'), {'b'});
  });

  test('cyclicGroupIds finds only the groups on a loop', () {
    final groups = [g('a', 'b'), g('b', 'a'), g('c', 'a'), g('d')];
    expect(cyclicGroupIds(groups), {'a', 'b'});
    expect(cyclicGroupIds([g('x'), g('y', 'x')]), isEmpty);
  });
}
