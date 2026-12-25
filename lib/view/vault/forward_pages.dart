import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// One-line description of a rule, for lists.
String describeForward(PortForward f) {
  final bind = '${f.bindHost}:${f.bindPort}';
  return switch (f.kind) {
    ForwardKind.local =>
      'Local $bind -> ${f.destHost ?? '?'}:${f.destPort ?? '?'}',
    ForwardKind.remote =>
      'Remote $bind -> ${f.destHost ?? '?'}:${f.destPort ?? '?'}',
    ForwardKind.dynamic => 'SOCKS proxy on $bind',
  };
}

/// Port forwarding rules (Vault > Port forwarding).
class ForwardsPage extends StatelessWidget {
  const ForwardsPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    return EntryListPage(
      title: 'Forwarding',
      showBack: showBack,
      deleteNoun: 'rule',
      deleteMany: s.store.deleteAll,
      searchHint: 'Search rules',
      entries: () => [
        for (final f in s.forwards.list())
          ListEntry(
            id: f.id,
            title: f.label.isEmpty ? describeForward(f) : f.label,
            subtitle:
                '${s.hosts.get(f.hostId)?.label ?? 'No host'}  ${describeForward(f)}',
            subtitleIcon: Icons.swap_horiz_rounded,
            leading: const BIconTile(icon: Icons.arrow_forward_rounded),
            updatedAt: s.store.get(f.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, ForwardEditor(forward: f)),
            onEdit: (ctx) => pushPage<void>(ctx, ForwardEditor(forward: f)),
            delete: () => s.forwards.delete(f.id),
            restore: () => s.store.restore(f.id),
          ),
      ],
      changes: [s.forwards.watch(), s.hosts.watch()],
      onAdd: (ctx) => pushPage<void>(ctx, const ForwardEditor()),
      empty: (ctx) => const BEmptyState(
        icon: Icons.arrow_forward_rounded,
        title: 'Set up port forwarding',
        text:
            'Save port forwarding to access databases, web apps, and other '
            'services.',
      ),
    );
  }
}

/// Create or edit a port forwarding rule. With [draftHostId] set (the host
/// editor), the rule is returned through `Navigator.pop` and not saved.
class ForwardEditor extends StatefulWidget {
  const ForwardEditor({
    super.key,
    this.forward,
    this.draftHostId,
    this.draftHostName,
  });

  final PortForward? forward;
  final String? draftHostId;
  final String? draftHostName;

  @override
  State<ForwardEditor> createState() => _ForwardEditorState();
}

class _ForwardEditorState extends State<ForwardEditor>
    with SaveGuard<ForwardEditor> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.forward?.label);
  late final _bindHost = TextEditingController(
    text: widget.forward?.bindHost ?? '127.0.0.1',
  );
  late final _bindPort = TextEditingController(
    text: widget.forward == null ? '' : '${widget.forward!.bindPort}',
  );
  late final _destHost = TextEditingController(text: widget.forward?.destHost);
  late final _destPort = TextEditingController(
    text: widget.forward?.destPort == null ? '' : '${widget.forward!.destPort}',
  );
  late ForwardKind _kind = widget.forward?.kind ?? ForwardKind.local;
  late String? _hostId = widget.draftHostId ?? widget.forward?.hostId;

  bool get _isDraft => widget.draftHostId != null;

  @override
  void dispose() {
    for (final c in [_label, _bindHost, _bindPort, _destHost, _destPort]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    if (_hostId == null || (_hostId!.isEmpty && !_isDraft)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose the host to forward through')),
      );
      return;
    }
    final rule = PortForward(
      id: widget.forward?.id ?? '',
      label: _label.text.trim(),
      hostId: _hostId!,
      kind: _kind,
      bindHost: _bindHost.text.trim().isEmpty
          ? '127.0.0.1'
          : _bindHost.text.trim(),
      bindPort: int.parse(_bindPort.text.trim()),
      destHost: _kind == ForwardKind.dynamic ? null : _destHost.text.trim(),
      destPort: _kind == ForwardKind.dynamic
          ? null
          : int.parse(_destPort.text.trim()),
    );
    if (_isDraft) {
      Navigator.of(context).pop(rule);
      return;
    }
    await _services.forwards.save(rule);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  String? _port(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    return n == null || n < 1 || n > 65535 ? 'Number 1-65535' : null;
  }

  String? _required(String? v) =>
      v == null || v.trim().isEmpty ? 'Required' : null;

  static const _explain = {
    ForwardKind.local:
        'Local: connections to a port on this device are carried through the '
        'host to an address it can reach.',
    ForwardKind.remote:
        'Remote: a port on the host is carried back to an address this '
        'device can reach.',
    ForwardKind.dynamic:
        'Dynamic: a SOCKS proxy on this device that sends traffic out '
        'through the host.',
  };

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final hostName = _isDraft
        ? widget.draftHostName
        : (_hostId == null ? null : _services.hosts.get(_hostId!)?.label);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.forward == null ? 'New rule' : 'Edit rule'),
        actions: [
          IconButton(
            key: const Key('saveForward'),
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
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<ForwardKind>(
                key: const Key('forwardKind'),
                segments: const [
                  ButtonSegment(value: ForwardKind.local, label: Text('Local')),
                  ButtonSegment(
                    value: ForwardKind.remote,
                    label: Text('Remote'),
                  ),
                  ButtonSegment(
                    value: ForwardKind.dynamic,
                    label: Text('Dynamic'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _explain[_kind]!,
                  style: TextStyle(color: b.fg2),
                ),
              ),
              EditorSection(
                children: [
                  TextFormField(
                    key: const Key('forwardLabel'),
                    controller: _label,
                    decoration: const InputDecoration(labelText: 'Label'),
                  ),
                  if (!_isDraft)
                    ChooserField(
                      key: const Key('forwardHost'),
                      icon: Icons.dns_rounded,
                      label: 'Intermediate host',
                      value: hostName,
                      onTap: () async {
                        final id = await chooseOne(
                          context,
                          title: 'Host',
                          allowNone: false,
                          current: _hostId,
                          options: [
                            for (final h in _services.hosts.list())
                              (h.id, h.label.isEmpty ? h.address : h.label),
                          ],
                          emptyText: 'No hosts yet.',
                        );
                        if (id != null) {
                          setState(() => _hostId = id);
                        }
                      },
                    ),
                  TextFormField(
                    key: const Key('forwardBindHost'),
                    controller: _bindHost,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    decoration: const InputDecoration(
                      labelText: 'Bind address',
                    ),
                  ),
                  TextFormField(
                    key: const Key('forwardBindPort'),
                    controller: _bindPort,
                    decoration: InputDecoration(
                      labelText: _kind == ForwardKind.remote
                          ? 'Port on the host'
                          : 'Local port',
                    ),
                    keyboardType: TextInputType.number,
                    validator: _port,
                  ),
                  if (_kind != ForwardKind.dynamic) ...[
                    TextFormField(
                      key: const Key('forwardDestHost'),
                      controller: _destHost,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.none,
                      decoration: const InputDecoration(
                        labelText: 'Destination address',
                      ),
                      validator: _required,
                    ),
                    TextFormField(
                      key: const Key('forwardDestPort'),
                      controller: _destPort,
                      decoration: const InputDecoration(
                        labelText: 'Destination port',
                      ),
                      keyboardType: TextInputType.number,
                      validator: _port,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
