import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/duplicate_host.dart';
import 'package:termiux/core/ui/os_icons.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Add or edit a host. [host] null means a new one; [prefill] seeds the form
/// of a new host (quick start from the empty state, quick connect).
class HostEditor extends StatefulWidget {
  const HostEditor({super.key, this.host, this.prefill, this.groupId});

  final Host? host;
  final Host? prefill;
  final String? groupId;

  @override
  State<HostEditor> createState() => _HostEditorState();
}

class _HostEditorState extends State<HostEditor> with SaveGuard<HostEditor> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  late final Host? _seed = widget.host ?? widget.prefill;
  late final _label = TextEditingController(text: _seed?.label);
  late final _address = TextEditingController(text: _seed?.address);
  late final _port = TextEditingController(text: '${_seed?.port ?? 22}');
  late final _username = TextEditingController(text: _seed?.username);
  late final _password = TextEditingController(text: _seed?.auth?.password);
  late final _tags = TextEditingController(text: _seed?.tags.join(', '));
  late final _keepAlive = TextEditingController(
    text: '${_seed?.keepAlive.inSeconds ?? 30}',
  );
  late AuthKind _authKind = _seed?.auth?.kind ?? AuthKind.password;
  late String? _refId = _seed?.auth?.refId;
  late String? _groupId = _seed?.groupId ?? widget.groupId;
  late String? _jumpHostId = _seed?.jumpHostId;
  late String? _snippetId = _seed?.startupSnippetId;
  late final List<PortForward> _rules = [
    if (widget.host != null)
      for (final f in _services.forwards.list())
        if (f.hostId == widget.host!.id) f,
  ];
  final _removedRules = <String>[];
  var _showPassword = false;

  @override
  void dispose() {
    for (final c in [
      _label,
      _address,
      _port,
      _username,
      _password,
      _tags,
      _keepAlive,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _savedId;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    final auth = switch (_authKind) {
      AuthKind.password =>
        _password.text.isEmpty ? null : AuthRef.password(_password.text),
      AuthKind.key => _refId == null ? null : AuthRef.key(_refId!),
      AuthKind.identity => _refId == null ? null : AuthRef.identity(_refId!),
    };
    final old = widget.host;
    final dup = findDuplicateHost(
      _services.hosts.list(),
      address: _address.text,
      port: int.parse(_port.text.trim()),
      username: _username.text,
      exceptId: old?.id ?? _savedId,
    );
    if (dup != null) {
      final choice = await askDuplicateHost(context, dup);
      if (!mounted || choice == null) return;
      if (choice == DuplicateChoice.openExisting) {
        unawaited(
          Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => HostEditor(host: dup)),
          ),
        );
        return;
      }
    }
    final saved = await _services.hosts.save(
      Host(
        id: old?.id ?? _savedId ?? '',
        label: _label.text.trim().isEmpty
            ? _address.text.trim()
            : _label.text.trim(),
        address: _address.text.trim(),
        port: int.parse(_port.text.trim()),
        username: _username.text.trim(),
        auth: auth,
        groupId: _groupId,
        tags: [
          for (final t in _tags.text.split(','))
            if (t.trim().isNotEmpty) t.trim(),
        ],
        jumpHostId: _jumpHostId,
        osId: old?.osId ?? _seed?.osId,
        prettyName: old?.prettyName ?? _seed?.prettyName,
        keepAlive: Duration(seconds: int.parse(_keepAlive.text.trim())),
        startupSnippetId: _snippetId,
      ),
    );
    // A retry after a later write failed updates this host, not a new one.
    _savedId = saved.id;
    await _services.forwards.deleteAll(_removedRules);
    await _services.forwards.saveAll([
      for (final r in _rules)
        PortForward(
          id: r.id,
          label: r.label,
          hostId: saved.id,
          kind: r.kind,
          bindHost: r.bindHost,
          bindPort: r.bindPort,
          destHost: r.destHost,
          destPort: r.destPort,
        ),
    ]);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  String? _required(String? v) =>
      v == null || v.trim().isEmpty ? 'Required' : null;

  String? _portCheck(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    return n == null || n < 1 || n > 65535 ? 'Number 1-65535' : null;
  }

  String? _keepAliveCheck(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    return n == null || n < 0 ? 'Seconds, 0 turns it off' : null;
  }

  Future<void> _pickGroup() async {
    final c = await chooseGroup(context, current: _groupId);
    if (c != null) {
      setState(() => _groupId = c.clear ? null : c.id);
    }
  }

  Future<void> _pickRef() async {
    final isKey = _authKind == AuthKind.key;
    final options = isKey
        ? [for (final k in _services.keys.list()) (k.id, k.label)]
        : [for (final i in _services.identities.list()) (i.id, i.label)];
    final id = await chooseOne(
      context,
      title: isKey ? 'Select key' : 'Select identity',
      options: options,
      current: _refId,
      emptyText: isKey
          ? 'No keys yet. Add one under Keychain.'
          : 'No identities yet. Add one under Keychain.',
    );
    if (id != null) {
      setState(() => _refId = id == chooseNone ? null : id);
    }
  }

  Future<void> _pickJump() async {
    final id = await chooseOne(
      context,
      title: 'Jump host',
      options: [
        for (final h in _services.hosts.list())
          if (h.id != widget.host?.id)
            (h.id, h.label.isEmpty ? h.address : h.label),
      ],
      current: _jumpHostId,
      emptyText: 'No other hosts yet.',
    );
    if (id != null) {
      setState(() => _jumpHostId = id == chooseNone ? null : id);
    }
  }

  Future<void> _pickSnippet() async {
    final id = await chooseOne(
      context,
      title: 'Startup snippet',
      options: [for (final s in _services.snippets.list()) (s.id, s.label)],
      current: _snippetId,
      emptyText: 'No snippets yet.',
    );
    if (id != null) {
      setState(() => _snippetId = id == chooseNone ? null : id);
    }
  }

  Future<void> _addRule({PortForward? edit, int? index}) async {
    final rule = await pushPage<PortForward>(
      context,
      ForwardEditor(
        forward: edit,
        draftHostId: widget.host?.id ?? '',
        draftHostName: _label.text.trim().isEmpty
            ? _address.text.trim()
            : _label.text.trim(),
      ),
    );
    if (rule == null) {
      return;
    }
    setState(() {
      if (index != null) {
        _rules[index] = rule;
      } else {
        _rules.add(rule);
      }
    });
  }

  String? _refName() {
    if (_refId == null) {
      return null;
    }
    return _authKind == AuthKind.key
        ? _services.keys.get(_refId!)?.label
        : _services.identities.get(_refId!)?.label;
  }

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final groupName = _groupId == null
        ? null
        : _services.groups.get(_groupId!)?.name;
    final jumpName = _jumpHostId == null
        ? null
        : _services.hosts.get(_jumpHostId!)?.label;
    final snippetName = _snippetId == null
        ? null
        : _services.snippets.get(_snippetId!)?.label;
    final osId = widget.host?.osId ?? _seed?.osId;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.host == null ? 'New Host' : 'Edit Host'),
        actions: [
          IconButton(
            key: const Key('saveHost'),
            tooltip: 'Save',
            icon: const Icon(Icons.check_rounded),
            onPressed: saving ? null : () => guardedSave(_save),
          ),
        ],
      ),
      body: PageFrame(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            children: [
              BPanel(
                margin: const EdgeInsets.only(bottom: AppSpace.s12),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_rounded, size: 18, color: b.fg2),
                    const SizedBox(width: 8),
                    Text(
                      'Personal Vault',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ],
                ),
              ),
              EditorSection(
                children: [
                  EditorField(
                    key: const Key('hostLabel'),
                    controller: _label,
                    label: 'Alias',
                  ),
                  EditorField(
                    key: const Key('hostAddress'),
                    controller: _address,
                    label: 'Hostname or IP address',
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    validator: _required,
                  ),
                  ChooserField(
                    key: const Key('hostGroup'),
                    icon: Icons.folder_outlined,
                    label: 'Group',
                    value: groupName,
                    onTap: _pickGroup,
                    onClear: () => setState(() => _groupId = null),
                  ),
                  EditorField(
                    key: const Key('hostTags'),
                    controller: _tags,
                    label: 'Tags',
                    autocorrect: false,
                  ),
                  Row(
                    children: [
                      OsTile(osId: osId, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          osSlug(osId) == null
                              ? 'OS is detected after the first connection'
                              : 'Detected OS: ${_seed?.prettyName ?? osSlug(osId)}',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: b.fg3Text),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              EditorSection(
                title: 'SSH',
                children: [
                  EditorField(
                    key: const Key('hostKeepAlive'),
                    controller: _keepAlive,
                    label: 'Keep-alive interval (seconds)',
                    keyboardType: TextInputType.number,
                    validator: _keepAliveCheck,
                  ),
                  EditorField(
                    key: const Key('hostPort'),
                    controller: _port,
                    label: 'Port',
                    keyboardType: TextInputType.number,
                    validator: _portCheck,
                  ),
                ],
              ),
              EditorSection(
                title: 'Credentials',
                children: [
                  EditorField(
                    key: const Key('hostUsername'),
                    controller: _username,
                    label: 'Username',
                    autocorrect: false,
                  ),
                  SegmentedButton<AuthKind>(
                    key: const Key('authKind'),
                    segments: const [
                      ButtonSegment(
                        value: AuthKind.password,
                        label: Text('Password'),
                      ),
                      ButtonSegment(value: AuthKind.key, label: Text('Key')),
                      ButtonSegment(
                        value: AuthKind.identity,
                        label: Text('Identity'),
                      ),
                    ],
                    selected: {_authKind},
                    onSelectionChanged: (s) => setState(() {
                      _authKind = s.first;
                      _refId = null;
                    }),
                  ),
                  if (_authKind == AuthKind.password)
                    EditorField(
                      key: const Key('hostPassword'),
                      controller: _password,
                      label: 'Password',
                      obscureText: !_showPassword,
                      suffix: IconButton(
                        tooltip:
                            _showPassword ? 'Hide password' : 'Show password',
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                    )
                  else
                    ChooserField(
                      key: const Key('hostRef'),
                      icon: _authKind == AuthKind.key
                          ? Icons.key_rounded
                          : Icons.person_outline_rounded,
                      label: _authKind == AuthKind.key ? 'Key' : 'Identity',
                      value: _refName(),
                      onTap: _pickRef,
                      onClear: () => setState(() => _refId = null),
                    ),
                ],
              ),
              EditorSection(
                title: 'Connection',
                children: [
                  ChooserField(
                    key: const Key('hostJump'),
                    icon: Icons.alt_route_rounded,
                    label: 'Jump host',
                    value: jumpName,
                    onTap: _pickJump,
                    onClear: () => setState(() => _jumpHostId = null),
                  ),
                  ChooserField(
                    key: const Key('hostSnippet'),
                    icon: Icons.data_object_rounded,
                    label: 'Startup snippet',
                    value: snippetName,
                    onTap: _pickSnippet,
                    onClear: () => setState(() => _snippetId = null),
                  ),
                ],
              ),
              EditorSection(
                title: 'Port forwarding rules',
                children: [
                  if (_rules.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No rules for this host.',
                        style: TextStyle(color: b.fg3Text),
                      ),
                    ),
                  for (var i = 0; i < _rules.length; i++)
                    BRow(
                      key: Key('rule_$i'),
                      padding: EdgeInsets.zero,
                      divider: false,
                      leading: Icon(
                        Icons.arrow_forward_rounded,
                        size: 20,
                        color: b.fg2,
                      ),
                      title: _rules[i].label.isEmpty
                          ? describeForward(_rules[i])
                          : _rules[i].label,
                      subtitle: describeForward(_rules[i]),
                      onTap: () => _addRule(edit: _rules[i], index: i),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        tooltip: 'Remove rule',
                        onPressed: () => setState(() {
                          final r = _rules.removeAt(i);
                          if (r.id.isNotEmpty) {
                            _removedRules.add(r.id);
                          }
                        }),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('addRule'),
                      onPressed: _addRule,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add rule'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
