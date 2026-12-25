import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/group_tree.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Create or edit a group (alias and parent group).
class GroupEditor extends StatefulWidget {
  const GroupEditor({super.key, this.group, this.parentId});

  final HostGroup? group;
  final String? parentId;

  @override
  State<GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<GroupEditor> with SaveGuard<GroupEditor> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.group?.name);
  late String? _parentId = widget.group?.parentId ?? widget.parentId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    await _services.groups.save(
      HostGroup(
        id: widget.group?.id ?? '',
        name: _name.text.trim(),
        parentId: _parentId,
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => guardPop(_editor(context));

  Widget _editor(BuildContext context) {
    final parent = _parentId == null
        ? null
        : _services.groups.get(_parentId!)?.name;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.group == null ? 'New group' : 'Edit group'),
        actions: [
          IconButton(
            key: const Key('saveGroup'),
            tooltip: 'Save',
            icon: const Icon(Icons.check_rounded),
            onPressed: saving ? null : () => guardedSave(_save),
          ),
        ],
      ),
      body: PageFrame(
        child: Form(
          key: _form,
          onChanged: markEdited,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EditorSection(
                children: [
                  TextFormField(
                    key: const Key('groupName'),
                    controller: _name,
                    autofocus: widget.group == null,
                    decoration: const InputDecoration(labelText: 'Alias'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  ChooserField(
                    icon: Icons.folder_outlined,
                    label: 'Parent group',
                    value: parent,
                    onTap: () async {
                      final c = await chooseGroup(
                        context,
                        current: _parentId,
                        exclude: widget.group?.id,
                        excludeIds: widget.group == null
                            ? const {}
                            : descendantIds(
                                _services.groups.list(),
                                widget.group!.id,
                              ),
                      );
                      if (c != null) {
                        edited(() => _parentId = c.clear ? null : c.id);
                      }
                    },
                    onClear: () => edited(() => _parentId = null),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
