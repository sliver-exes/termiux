import 'dart:async';
import 'package:flutter/material.dart';
import 'package:termiux/core/duplicate_host.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/view/session/session_kind_icon.dart';

/// Bottom sheet for the "+" button: quick-connect field plus saved hosts.
class HostPickerSheet extends StatefulWidget {
  const HostPickerSheet({
    super.key,
    required this.hosts,
    this.recentIds = const [],
    this.kind = SessionKind.terminal,
  });
  final SessionKind kind;
  final List<Host> hosts;

  /// Ids of recently connected hosts, newest first; shown on top.
  final List<String> recentIds;

  @override
  State<HostPickerSheet> createState() => _HostPickerSheetState();
}

class _HostPickerSheetState extends State<HostPickerSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _quick() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final t = parseQuickConnect(text);
    final host = t == null
        ? Host(label: text, address: text)
        : Host(
            label: t.host,
            address: t.host,
            port: t.port,
            username: t.username,
          );
    final dup = findDuplicateHost(
      widget.hosts,
      address: host.address,
      port: host.port,
      username: host.username,
    );
    if (dup != null) {
      final choice = await askDuplicateHost(context, dup);
      if (!mounted || choice == null) return;
      if (choice == DuplicateChoice.openExisting) {
        Navigator.pop(context, dup);
        return;
      }
    }
    if (mounted) Navigator.pop(context, host);
  }

  Widget _tile(Host h) => ListTile(
    key: Key('tabHost_${h.id}'),
    leading: TxLeading(sessionKindIcon(widget.kind)),
    title: Text(h.label),
    subtitle: Text(
      '${h.username.isEmpty ? '' : '${h.username}@'}'
      '${h.address}',
    ),
    // Saved credentials are used by the connect flow: one tap connects.
    onTap: () => Navigator.pop(context, h),
  );

  @override
  Widget build(BuildContext context) {
    final byId = {for (final h in widget.hosts) h.id: h};
    final recent = [
      for (final id in widget.recentIds)
        if (byId[id] != null) byId[id]!,
    ];
    final rest = [
      for (final h in widget.hosts)
        if (!widget.recentIds.contains(h.id)) h,
    ];
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('tabQuickField'),
                controller: _controller,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _quick(),
                decoration: InputDecoration(
                  labelText: 'Type IP address or hostname',
                  suffixIcon: IconButton(
                    key: const Key('tabQuickGo'),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: _quick,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (recent.isNotEmpty)
                    const Padding(
                      key: Key('tabRecentHeader'),
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Text('Recent'),
                    ),
                  for (final h in recent) _tile(h),
                  for (final h in rest) _tile(h),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
