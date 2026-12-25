import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/group_tree.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/ui/os_icons.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/widgets/b_action_sheet.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/ui/widgets/b_input.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/dual_sftp_screen.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/group_editor.dart';
import 'package:termiux/view/vault/host_editor.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/snippet_pages.dart';

/// Hosts list: groups first, then hosts. Tapping a group opens it (the same
/// page filtered to its children); tapping a host connects.
class HostsPage extends StatelessWidget {
  const HostsPage({super.key, this.group, this.showBack = true});

  final HostGroup? group;
  final bool showBack;

  String _subtitle(Host h) {
    final parts = <String>['ssh'];
    if (h.username.isNotEmpty) {
      parts.add(h.username);
    }
    final os = h.prettyName ?? osSlug(h.osId);
    if (os != null) {
      parts.add(os);
    }
    return parts.join(', ');
  }

  List<ListEntry> _entries(BuildContext context, HostGroup? group) {
    final s = Services.instance;
    final groups = s.groups.list();
    final groupIds = {for (final g in groups) g.id};
    final here = group?.id;
    final cyclic = cyclicGroupIds(groups);
    // A host or group whose parent was deleted shows at the top level.
    bool inHere(String? parent) => here == null
        ? (parent == null || !groupIds.contains(parent))
        : parent == here;
    final hosts = s.hosts.list();
    int updated(String id) => s.store.get(id)?.updatedAt ?? 0;
    return [
      for (final g in groups)
        if (inHere(g.parentId) || (here == null && cyclic.contains(g.id)))
          ListEntry(
            id: g.id,
            title: g.name,
            subtitle: _count(hosts.where((h) => h.groupId == g.id).length),
            subtitleIcon: Icons.dns_rounded,
            leading: const BIconTile(icon: Icons.dashboard_rounded, size: 30),
            section: 'Groups',
            updatedAt: updated(g.id),
            onOpen: (ctx) => Navigator.of(ctx).push(
              MaterialPageRoute<void>(builder: (_) => HostsPage(group: g)),
            ),
            onEdit: (ctx) => pushPage<void>(ctx, GroupEditor(group: g)),
            delete: () => s.groups.delete(g.id),
            restore: () => s.store.restore(g.id),
            data: g,
          ),
      for (final h in hosts)
        if (inHere(h.groupId))
          ListEntry(
            id: h.id,
            title: h.label.isEmpty ? h.address : h.label,
            subtitle: _subtitle(h),
            subtitleIcon: Icons.terminal_rounded,
            leading: OsTile(osId: h.osId, size: 30),
            section: 'Hosts',
            searchText: '${h.address} ${h.username} ${h.tags.join(' ')}',
            tags: h.tags,
            updatedAt: updated(h.id),
            onOpen: (ctx) => startConnect(ctx, h),
            onEdit: (ctx) => pushPage<void>(ctx, HostEditor(host: h)),
            delete: () => s.hosts.delete(h.id),
            restore: () => s.store.restore(h.id),
            skipConfirmWhenAllowed: true,
            data: h,
          ),
    ];
  }

  static String _count(int n) => '$n ${n == 1 ? 'Host' : 'Hosts'}';

  List<MenuAction> _more(List<ListEntry> selected) {
    final hosts = [
      for (final e in selected)
        if (e.data is Host) e.data! as Host,
    ];
    if (hosts.isEmpty || hosts.length != selected.length) {
      return const [];
    }
    final s = Services.instance;
    return [
      MenuAction('Connect', (ctx, _) => startConnect(ctx, hosts.first)),
      MenuAction('Connect via SFTP', (ctx, _) => openSftp(ctx, hosts.first)),
      MenuAction('Dual-pane SFTP', (ctx, _) => openDualSftp(ctx)),
      MenuAction('Transfers', (ctx, _) => openTransfers(ctx)),
      MenuAction('Transfer...', (ctx, _) => openServerToServerTransfer(ctx)),
      MenuAction('Change group', (ctx, _) async {
        final picked = await chooseGroup(ctx, current: hosts.first.groupId);
        if (picked == null) {
          return;
        }
        for (final h in hosts) {
          await s.hosts.save(
            picked.clear
                ? h.copyWith(clearGroup: true)
                : h.copyWith(groupId: picked.id),
          );
        }
      }),
      MenuAction('Duplicate', (ctx, _) async {
        for (final h in hosts) {
          await s.hosts.save(
            Host(
              label: '${h.label} copy',
              address: h.address,
              port: h.port,
              username: h.username,
              auth: h.auth,
              groupId: h.groupId,
              tags: h.tags,
              jumpHostId: h.jumpHostId,
              osId: h.osId,
              prettyName: h.prettyName,
              keepAlive: h.keepAlive,
              startupSnippetId: h.startupSnippetId,
            ),
          );
        }
      }),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final open = group;
    if (open == null) {
      return _list(context, null);
    }
    // The sub-page follows the group by id: a rename shows at once and a
    // deleted group closes the page.
    final groups = Services.instance.groups;
    return StreamBuilder<Object?>(
      stream: groups.watch(),
      builder: (context, _) {
        final live = groups.list().where((g) => g.id == open.id).firstOrNull;
        if (live == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // Remove this page's own route: a page opened above it (an
            // editor) stays, and a second callback finds it already gone.
            final route = ModalRoute.of(context);
            if (context.mounted && route != null && route.isActive) {
              route.navigator?.removeRoute(route);
            }
          });
          return const Scaffold();
        }
        return _list(context, live);
      },
    );
  }

  Widget _list(BuildContext context, HostGroup? group) {
    final s = Services.instance;
    return EntryListPage(
      title: group?.name ?? 'Hosts',
      showBack: showBack,
      backLabel: group == null ? 'Vault' : 'Hosts',
      searchHint: 'Search hosts and groups',
      deleteNoun: 'item',
      deleteMany: s.store.deleteAll,
      entries: () => _entries(context, group),
      changes: [s.hosts.watch(), s.groups.watch()],
      moreActions: _more,
      fabItems: (ctx) => [
        BSheetItem(
          Icons.dns_rounded,
          'New host',
          () => pushPage<void>(ctx, HostEditor(groupId: group?.id)),
          key: const Key('newHost'),
        ),
        BSheetItem(
          Icons.dashboard_rounded,
          'New group',
          () => pushPage<void>(ctx, GroupEditor(parentId: group?.id)),
          key: const Key('newGroup'),
        ),
        BSheetItem(
          Icons.key_rounded,
          'New key',
          () => showNewKeySheet(ctx),
          key: const Key('newKey'),
          dividerBefore: true,
        ),
        BSheetItem(
          Icons.data_object_rounded,
          'New snippet',
          () => pushPage<void>(ctx, const SnippetEditor()),
          key: const Key('newSnippet'),
        ),
        BSheetItem(
          Icons.arrow_forward_rounded,
          'New forward rule',
          () => pushPage<void>(ctx, const ForwardEditor()),
          key: const Key('newForward'),
        ),
      ],
      empty: (ctx) => _HostsEmpty(groupId: group?.id),
    );
  }
}

class _HostsEmpty extends StatefulWidget {
  const _HostsEmpty({this.groupId});

  final String? groupId;

  @override
  State<_HostsEmpty> createState() => _HostsEmptyState();
}

class _HostsEmptyState extends State<_HostsEmpty> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _continue() {
    final target = parseQuickConnect(_controller.text);
    final text = _controller.text.trim();
    pushPage<void>(
      context,
      HostEditor(
        groupId: widget.groupId,
        prefill: target == null
            ? Host(label: text, address: text)
            : Host(
                label: target.host,
                address: target.host,
                port: target.port,
                username: target.username,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BEmptyState(
      icon: Icons.dns_rounded,
      title: 'Create host',
      text: 'Save your connection details as hosts to connect in one tap.',
      actionLabel: 'Continue',
      onAction: _continue,
      child: BInput(
        key: const Key('quickHostField'),
        controller: _controller,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _continue(),
        labelText: 'Type IP address or hostname',
        mono: true,
      ),
    );
  }
}
