import 'dart:async';
import 'package:flutter/material.dart';
import 'package:termiux/core/duplicate_host.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_input.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';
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

  Widget _tile(Host h) => BRow(
    key: Key('tabHost_${h.id}'),
    leading: Icon(sessionKindIcon(widget.kind)),
    title: h.label,
    subtitle:
        '${h.username.isEmpty ? '' : '${h.username}@'}'
        '${h.address}',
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
    // Header (if any) first, then the hosts: one lazy list.
    final offset = recent.isEmpty ? 0 : 1;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.screen,
                0,
                AppSpace.screen,
                AppSpace.s8,
              ),
              child: BInput(
                key: const Key('tabQuickField'),
                controller: _controller,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _quick(),
                labelText: 'Type IP address or hostname',
                suffix: IconButton(
                  key: const Key('tabQuickGo'),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: _quick,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: offset + recent.length + rest.length,
                itemBuilder: (context, i) {
                  if (offset == 1 && i == 0) {
                    return const Padding(
                      key: Key('tabRecentHeader'),
                      padding: EdgeInsets.fromLTRB(
                        AppSpace.screen,
                        0,
                        AppSpace.screen,
                        0,
                      ),
                      child: BSectionHeader('Recent'),
                    );
                  }
                  final k = i - offset;
                  return _tile(k < recent.length ? recent[k] : rest[k - recent.length]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
