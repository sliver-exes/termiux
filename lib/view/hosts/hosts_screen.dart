import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/hosts/host_edit_screen.dart';
import 'package:termiux/view/hosts/open_host_terminal.dart';

/// Host list: grouped, searchable (label, address, user, tags), add/edit.
class HostsScreen extends StatefulWidget {
  const HostsScreen({super.key});

  @override
  State<HostsScreen> createState() => _HostsScreenState();
}

class _HostsScreenState extends State<HostsScreen> {
  final _services = Services.instance;
  final _search = TextEditingController();
  late List<Host> _hosts = _services.hosts.list();
  late List<HostGroup> _groups = _services.groups.list();
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _subs
      ..add(
        _services.hosts.watch().listen((v) => setState(() => _hosts = v)),
      )
      ..add(
        _services.groups.watch().listen((v) => setState(() => _groups = v)),
      );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _search.dispose();
    super.dispose();
  }

  bool _matches(Host h, String q) =>
      q.isEmpty ||
      [h.label, h.address, h.username, ...h.tags].any(
        (s) => s.toLowerCase().contains(q),
      );

  Future<void> _addGroup() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name != null && name.isNotEmpty) {
      await _services.groups.save(HostGroup(name: name));
    }
  }

  void _edit(Host? host) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => HostEditScreen(host: host)),
  );

  void _open(Host host) => openHostTerminal(context, host);

  Future<void> _delete(Host host) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${host.label}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await _services.hosts.delete(host.id);
    }
  }

  Widget _tile(Host h) => GlassCard(
    margin: const EdgeInsets.only(bottom: 8),
    onTap: () => _open(h),
    child: ListTile(
      leading: const Icon(Icons.terminal_rounded),
      title: Text(h.label.isEmpty ? h.address : h.label),
      subtitle: Text(
        '${h.username.isEmpty ? '' : '${h.username}@'}${h.address}'
        '${h.port == 22 ? '' : ':${h.port}'}',
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => v == 'edit' ? _edit(h) : unawaited(_delete(h)),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final visible = _hosts.where((h) => _matches(h, q)).toList();
    final children = <Widget>[];
    final groupIds = {for (final g in _groups) g.id};
    for (final g in _groups) {
      final inGroup = visible.where((h) => h.groupId == g.id).toList();
      if (inGroup.isEmpty && q.isNotEmpty) {
        continue;
      }
      children
        ..add(_header(g.name))
        ..addAll(inGroup.map(_tile));
    }
    final loose = visible.where((h) => !groupIds.contains(h.groupId)).toList();
    if (loose.isNotEmpty) {
      if (_groups.isNotEmpty) {
        children.add(_header('Ungrouped'));
      }
      children.addAll(loose.map(_tile));
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: const Text('Hosts'),
        actions: [
          IconButton(
            tooltip: 'New group',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: _addGroup,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add host',
        onPressed: () => _edit(null),
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Search hosts',
                  ),
                ),
                const SizedBox(height: 12),
                if (children.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: Text('No hosts yet. Tap + to add one.')),
                  )
                else
                  ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(String name) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(name, style: Theme.of(context).textTheme.titleSmall),
  );
}
