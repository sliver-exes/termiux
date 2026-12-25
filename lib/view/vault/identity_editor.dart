import 'dart:async';
import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Identity: a named login (username plus password and/or key).
class IdentityEditor extends StatefulWidget {
  const IdentityEditor({super.key, this.identity});

  final Identity? identity;

  @override
  State<IdentityEditor> createState() => _IdentityEditorState();
}

class _IdentityEditorState extends State<IdentityEditor>
    with SaveGuard<IdentityEditor> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  bool _showPassword = false;
  late final _label = TextEditingController(text: widget.identity?.label);
  late final _user = TextEditingController(text: widget.identity?.username);
  late final _pass = TextEditingController(text: widget.identity?.password);
  late String? _keyId = widget.identity?.sshKeyId;

  @override
  void dispose() {
    for (final c in [_label, _user, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    await _services.identities.save(
      Identity(
        id: widget.identity?.id ?? '',
        label: _label.text.trim(),
        username: _user.text.trim(),
        password: _pass.text.isEmpty ? null : _pass.text,
        sshKeyId: _keyId,
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => guardPop(_editor(context));

  Widget _editor(BuildContext context) {
    String? required(String? v) =>
        v == null || v.trim().isEmpty ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.identity == null ? 'New identity' : 'Edit identity'),
        actions: [
          IconButton(
            key: const Key('saveIdentity'),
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
                    key: const Key('identityLabel'),
                    controller: _label,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: required,
                  ),
                  TextFormField(
                    key: const Key('identityUser'),
                    controller: _user,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: required,
                  ),
                  TextFormField(
                    controller: _pass,
                    obscureText: !_showPassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                    ),
                  ),
                  ChooserField(
                    icon: Icons.key_rounded,
                    label: 'Key',
                    value: _keyId == null
                        ? null
                        : _services.keys.get(_keyId!)?.label,
                    onClear: () => edited(() => _keyId = null),
                    onTap: () async {
                      final id = await chooseOne(
                        context,
                        title: 'Select key',
                        current: _keyId,
                        options: [
                          for (final k in _services.keys.list())
                            (k.id, k.label),
                        ],
                        emptyText: 'No keys yet.',
                      );
                      if (id != null) {
                        edited(() => _keyId = id == chooseNone ? null : id);
                      }
                    },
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
