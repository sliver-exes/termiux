import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/data/models/host.dart';

/// Add or edit a host. [host] null means a new one.
class HostEditScreen extends StatefulWidget {
  const HostEditScreen({super.key, this.host});

  final Host? host;

  @override
  State<HostEditScreen> createState() => _HostEditScreenState();
}

class _HostEditScreenState extends State<HostEditScreen> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.host?.label);
  late final _address = TextEditingController(text: widget.host?.address);
  late final _port = TextEditingController(
    text: '${widget.host?.port ?? 22}',
  );
  late final _username = TextEditingController(text: widget.host?.username);
  late final _password = TextEditingController(
    text: widget.host?.auth?.password,
  );
  late final _tags = TextEditingController(
    text: widget.host?.tags.join(', '),
  );
  late final _keepAlive = TextEditingController(
    text: '${widget.host?.keepAlive.inSeconds ?? 30}',
  );
  late AuthKind _authKind = widget.host?.auth?.kind ?? AuthKind.password;
  String? _refId;
  String? _groupId;
  String? _jumpHostId;

  @override
  void initState() {
    super.initState();
    _refId = widget.host?.auth?.refId;
    _groupId = widget.host?.groupId;
    _jumpHostId = widget.host?.jumpHostId;
  }

  @override
  void dispose() {
    for (final c in [_label, _address, _port, _username, _password, _tags, _keepAlive]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    final auth = switch (_authKind) {
      AuthKind.password => _password.text.isEmpty
          ? null
          : AuthRef.password(_password.text),
      AuthKind.key => _refId == null ? null : AuthRef.key(_refId!),
      AuthKind.identity => _refId == null ? null : AuthRef.identity(_refId!),
    };
    final old = widget.host;
    await _services.hosts.save(
      Host(
        id: old?.id ?? '',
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
        osId: old?.osId,
        keepAlive: Duration(seconds: int.parse(_keepAlive.text.trim())),
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  String? _required(String? v) =>
      v == null || v.trim().isEmpty ? 'Required' : null;

  String? _number(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    return n == null || n < 0 || n > 65535 ? 'Number 0-65535' : null;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _services.groups.list();
    final keys = _services.keys.list();
    final identities = _services.identities.list();
    final others = _services.hosts
        .list()
        .where((h) => h.id != widget.host?.id)
        .toList();
    const gap = SizedBox(height: 12);

    return Scaffold(
      appBar: GlassAppBar(
        title: Text(widget.host == null ? 'Add host' : 'Edit host'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextFormField(
                      controller: _label,
                      decoration: const InputDecoration(labelText: 'Label'),
                    ),
                    gap,
                    TextFormField(
                      controller: _address,
                      validator: _required,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Address',
                      ),
                    ),
                    gap,
                    TextFormField(
                      controller: _port,
                      validator: _number,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Port'),
                    ),
                    gap,
                    TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SegmentedButton<AuthKind>(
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
                      onSelectionChanged: (v) => setState(() {
                        _authKind = v.first;
                        _refId = null;
                      }),
                    ),
                    gap,
                    if (_authKind == AuthKind.password)
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password (empty: ask when connecting)',
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: _refId,
                        decoration: InputDecoration(
                          labelText: _authKind == AuthKind.key
                              ? 'SSH key'
                              : 'Identity',
                          helperText: (_authKind == AuthKind.key
                                  ? keys.isEmpty
                                  : identities.isEmpty)
                              ? 'None saved yet (Keychain arrives in a later release)'
                              : null,
                        ),
                        items: [
                          if (_authKind == AuthKind.key)
                            for (final k in keys)
                              DropdownMenuItem(value: k.id, child: Text(k.label))
                          else
                            for (final i in identities)
                              DropdownMenuItem(value: i.id, child: Text(i.label)),
                        ],
                        onChanged: (v) => setState(() => _refId = v),
                      ),
                  ],
                ),
              ),
              gap,
              GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    DropdownButtonFormField<String?>(
                      initialValue: groups.any((g) => g.id == _groupId)
                          ? _groupId
                          : null,
                      decoration: const InputDecoration(labelText: 'Group'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('None')),
                        for (final g in groups)
                          DropdownMenuItem(value: g.id, child: Text(g.name)),
                      ],
                      onChanged: (v) => setState(() => _groupId = v),
                    ),
                    gap,
                    TextFormField(
                      controller: _tags,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma separated)',
                      ),
                    ),
                    gap,
                    DropdownButtonFormField<String?>(
                      initialValue: others.any((h) => h.id == _jumpHostId)
                          ? _jumpHostId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Jump host',
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('None')),
                        for (final h in others)
                          DropdownMenuItem(value: h.id, child: Text(h.label)),
                      ],
                      onChanged: (v) => setState(() => _jumpHostId = v),
                    ),
                    gap,
                    TextFormField(
                      controller: _keepAlive,
                      validator: _number,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Keep-alive seconds (0 = off)',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
