import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/download_sink.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

enum SftpSort { name, size, modified }

/// An extra entry of the SFTP overflow menu (the tabs screen adds dual-pane
/// and transfers).
class SftpMenuAction {
  const SftpMenuAction({
    required this.key,
    required this.label,
    required this.onTap,
  });

  final Key key;
  final String label;
  final VoidCallback onTap;
}

/// SFTP browser over one [SftpClient]: navigate, sort, hidden files, rename,
/// delete, mkdir, chmod, small text editor, upload, download and a transfer
/// queue. Layout follows Termius's Android SFTP screen (own icons/text).
class SftpScreen extends StatefulWidget {
  const SftpScreen({
    super.key,
    required this.title,
    required this.client,
    this.initialPath,
    this.localIo = const DefaultSftpLocalIo(),
    this.downloadSink,
    this.onPick,
    this.onTransfer,
    this.onPathChanged,
    this.active = true,
    this.extraActions = const [],
  });

  final String title;
  final SftpClient client;
  final String? initialPath;
  final SftpLocalIo localIo;

  /// Where downloads end up; defaults to the platform sink (MediaStore
  /// Downloads/Termiux on Android).
  final DownloadSink? downloadSink;

  /// When set, the screen is a folder picker: shows a "Select this folder"
  /// bar that returns the path (used by the server-to-server form).
  final void Function(String path)? onPick;

  /// When set (SFTP tabs), long-press multi-selects entries and the app bar
  /// offers "Transfer to...". Called with the selected names and the folder.
  final Future<void> Function(List<SftpEntry> selected, String path)?
  onTransfer;

  /// Reports the folder being shown (the tab's "current path").
  final void Function(String path)? onPathChanged;

  /// False for a tab kept alive in the background: it must not take the back
  /// button.
  final bool active;

  /// Extra overflow-menu entries (the SFTP tabs screen adds dual-pane and
  /// transfers).
  final List<SftpMenuAction> extraActions;

  @override
  State<SftpScreen> createState() => _SftpScreenState();
}

class _SftpScreenState extends State<SftpScreen> {
  late final SftpOps _ops = SftpOps(widget.client);
  late final TransferQueue _queue = TransferQueue(
    onJobDone: (_) => unawaited(_load()),
  );
  String _path = '/';
  List<SftpEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  SftpSort _sort = SftpSort.name;
  bool _showHidden = false;
  bool _queueOpen = false;
  bool _searching = false;
  final _search = TextEditingController();
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _search.dispose();
    _queue.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    _path = widget.initialPath ?? await _ops.home();
    await _load();
  }

  Future<void> _load([String? path]) async {
    final target = path ?? _path;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.client.list(target);
      if (!mounted) return;
      setState(() {
        _path = target;
        _entries = list;
        _loading = false;
        _selected.clear();
      });
      widget.onPathChanged?.call(target);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  // Sorted and filtered rows, rebuilt only when an input changes (listing,
  // sort, hidden switch, search text), not on every build.
  List<SftpEntry> _visibleCache = const [];
  Object? _visibleKey;
  List<SftpEntry>? _lowerFor;
  List<String> _lowerNames = const [];

  List<SftpEntry> get _visible {
    final q = _searching ? _search.text.toLowerCase() : '';
    final key = (_entries, _sort, _showHidden, q);
    if (_visibleKey case (final List<SftpEntry> e, final SftpSort s, final bool h, final String t)
        when identical(e, _entries) && s == _sort && h == _showHidden && t == q) {
      return _visibleCache;
    }
    _visibleKey = key;
    return _visibleCache = _computeVisible(q);
  }

  List<SftpEntry> _computeVisible(String q) {
    if (!identical(_lowerFor, _entries)) {
      _lowerFor = _entries;
      _lowerNames = [for (final e in _entries) e.name.toLowerCase()];
    }
    final keyed = <(SftpEntry, String)>[
      for (var i = 0; i < _entries.length; i++)
        if ((_showHidden || !_entries[i].name.startsWith('.')) &&
            (q.isEmpty || _lowerNames[i].contains(q)))
          (_entries[i], _lowerNames[i]),
    ];
    keyed.sort((a, b) {
      if (a.$1.isDirectory != b.$1.isDirectory) {
        return a.$1.isDirectory ? -1 : 1;
      }
      return switch (_sort) {
        SftpSort.name => a.$2.compareTo(b.$2),
        SftpSort.size => b.$1.size.compareTo(a.$1.size),
        SftpSort.modified => (b.$1.modified ?? DateTime(0)).compareTo(
          a.$1.modified ?? DateTime(0),
        ),
      };
    });
    return [for (final k in keyed) k.$1];
  }

  void _toggleSelect(SftpEntry e) => setState(() {
    if (!_selected.remove(e.name)) _selected.add(e.name);
  });

  Future<void> _transferSelected() async {
    final cb = widget.onTransfer;
    if (cb == null || _selected.isEmpty) return;
    final picked = [
      for (final e in _entries)
        if (_selected.contains(e.name)) e,
    ];
    await cb(picked, _path);
    if (mounted) setState(_selected.clear);
  }

  void _toast(String msg) {
    final m = ScaffoldMessenger.of(context);
    // Replace, don't queue: "Saved to ..." must not wait behind "Downloading".
    m.removeCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } on Object catch (e) {
      if (mounted) _toast('$e');
    }
  }

  Future<String?> _askText(
    String title, {
    String initial = '',
    String label = 'Name',
  }) async {
    // Not disposed here: the dialog is still animating out when this returns.
    final ctl = TextEditingController(text: initial);
    return showTxDialog<String>(
      context: context,
      builder: (ctx) => TxDialog(
        title: Text(title),
        content: TextField(
          key: const Key('sftpTextInput'),
          controller: ctl,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('sftpTextOk'),
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(SftpEntry e) async {
    final name = await _askText('Rename', initial: e.name);
    if (name == null || name.isEmpty || name == e.name) return;
    await _guard(() async {
      await widget.client.rename(
        joinRemote(_path, e.name),
        joinRemote(_path, name),
      );
      await _load();
    });
  }

  Future<void> _delete(SftpEntry e) async {
    final ok = await showTxDialog<bool>(
      context: context,
      builder: (ctx) => TxDialog(
        title: Text('Delete ${e.name}?'),
        content: Text(
          e.isDirectory
              ? 'The folder and everything inside it will be removed from the server.'
              : 'The file will be removed from the server.',
        ),
        actions: [
          TextButton(
            key: const Key('deleteCancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('deleteConfirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _guard(() async {
      await _ops.deleteRecursive(joinRemote(_path, e.name));
      await _load();
    });
  }

  Future<void> _mkdir() async {
    final name = await _askText('New folder');
    if (name == null || name.isEmpty) return;
    await _guard(() async {
      await widget.client.mkdir(joinRemote(_path, name));
      await _load();
    });
  }

  Future<void> _chmod(SftpEntry e) async {
    final cur = e.permissions == null
        ? ''
        : (e.permissions! & 0x1ff).toRadixString(8);
    final text = await _askText(
      'Permissions',
      initial: cur,
      label: 'Octal mode, for example 755',
    );
    if (text == null) return;
    final mode = int.tryParse(text.trim(), radix: 8);
    if (mode == null || mode > 4095) {
      _toast('Enter an octal mode such as 644 or 755');
      return;
    }
    await _guard(() async {
      await _ops.chmod(joinRemote(_path, e.name), mode);
      await _load();
    });
  }

  Future<void> _edit(SftpEntry e) async {
    final full = joinRemote(_path, e.name);
    try {
      final text = await _ops.readText(full);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _TextEditor(
            name: e.name,
            initial: text,
            onSave: (t) => _ops.writeText(full, t),
          ),
        ),
      );
    } on Object catch (err) {
      if (mounted) _toast('$err');
    }
  }

  Future<void> _upload() async {
    final files = await widget.localIo.pickUploads();
    for (final local in files) {
      final name = p.basename(local);
      final remote = joinRemote(_path, name);
      _queue.add(
        TransferJob(
          name: name,
          upload: true,
          run: (cancel) => _ops.upload(local, remote, cancel),
        ),
      );
    }
    if (files.isNotEmpty) setState(() => _queueOpen = true);
  }

  Future<void> _download(SftpEntry e) async {
    final sink = widget.downloadSink ?? platformDownloadSink();
    final DownloadTarget? target;
    try {
      target = await sink.begin(e.name);
    } on Object catch (err) {
      if (mounted) _toast('$err');
      return;
    }
    if (target == null) return;
    final remote = joinRemote(_path, e.name);
    _queue.add(
      TransferJob(
        name: e.name,
        upload: false,
        run: (cancel) => publishWhenDone(
          target!,
          _ops.download(remote, target.localPath, cancel),
          isCancelled: () => cancel.isCancelled,
          onSaved: (loc) {
            if (mounted) _toast('Saved to $loc');
          },
          onError: (err) {
            if (mounted) _toast('Download failed: $err');
          },
        ),
      ),
    );
    setState(() => _queueOpen = true);
    _toast('Downloading ${e.name}');
  }

  void _actions(SftpEntry e) {
    showTxSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        Widget tile(IconData icon, String label, VoidCallback f) => ListTile(
          key: Key('action_$label'),
          leading: TxLeading(icon),
          title: Text(label),
          onTap: () {
            Navigator.pop(ctx);
            f();
          },
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: TxLeading(
                    e.isDirectory
                        ? Icons.folder_rounded
                        : Icons.insert_drive_file_rounded,
                  ),
                  title: Text(
                    e.name,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  subtitle: Text(_perm(e)),
                ),
                if (!e.isDirectory) ...[
                  tile(
                    Icons.download_rounded,
                    'Download',
                    () => unawaited(_download(e)),
                  ),
                  if (e.size <= 262144)
                    tile(Icons.edit_note_rounded, 'Edit', () => unawaited(_edit(e))),
                ],
                tile(
                  Icons.drive_file_rename_outline_rounded,
                  'Rename',
                  () => unawaited(_rename(e)),
                ),
                tile(
                  Icons.lock_outline_rounded,
                  'Permissions',
                  () => unawaited(_chmod(e)),
                ),
                tile(
                  Icons.delete_outline_rounded,
                  'Delete',
                  () => unawaited(_delete(e)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// `drwxr-xr-x` style mode string, empty when the server sent no mode.
  String _perm(SftpEntry e) {
    final m = e.permissions;
    if (m == null) return '';
    final b = StringBuffer(
      e.isDirectory
          ? 'd'
          : e.isSymlink
          ? 'l'
          : '-',
    );
    for (var i = 8; i >= 0; i--) {
      b.write((m >> i) & 1 == 1 ? 'rwx'[(8 - i) % 3] : '-');
    }
    return b.toString();
  }

  Widget _toolbar(BuildContext context) {
    final tx = context.tx;
    final picking = widget.onPick != null;
    Widget box(Widget child, {double width = 48}) =>
        SizedBox(width: width, height: 46.1, child: Center(child: child));
    if (_selected.isNotEmpty) {
      return SizedBox(
        height: 46.1,
        child: Row(
          children: [
            IconButton(
              key: const Key('sftpClearSelection'),
              tooltip: 'Clear selection',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => setState(_selected.clear),
            ),
            Expanded(
              child: Text(
                '${_selected.length} selected',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (widget.onTransfer != null)
              TextButton.icon(
                key: const Key('sftpTransferTo'),
                onPressed: () => unawaited(_transferSelected()),
                icon: const Icon(Icons.drive_file_move_rounded),
                label: const Text('Transfer to…'),
              ),
            if (_selected.length == 1)
              IconButton(
                key: const Key('sftpSelectionActions'),
                tooltip: 'Actions',
                icon: const Icon(Icons.edit_note_rounded),
                onPressed: () {
                  final e = _entries.where((e) => e.name == _selected.first);
                  if (e.isNotEmpty) _actions(e.first);
                },
              ),
            _menu(),
          ],
        ),
      );
    }
    if (_searching) {
      return SizedBox(
        height: 46.1,
        child: Row(
          children: [
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('sftpSearchField'),
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search in this folder',
                  isDense: true,
                  filled: true,
                  fillColor: tx.chip,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Tx.radiusPill),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            box(
              IconButton(
                key: const Key('sftpSearchClose'),
                tooltip: 'Close search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() {
                  _searching = false;
                  _search.clear();
                }),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: 46.1,
      child: Row(
        children: [
          Expanded(
            child: _Breadcrumb(path: _path, onGo: (d) => unawaited(_load(d))),
          ),
          if (!picking)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: 46.1,
                child: Center(
              child: InkWell(
                key: const Key('sftpUpload'),
                borderRadius: BorderRadius.circular(6),
                onTap: _upload,
                child: TxCard(
                  fill: TxFill.variant,
                  radius: 6,
                  height: 32,
                  padding: const EdgeInsets.only(left: 8, right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.file_upload_outlined, size: 16, color: tx.text),
                      const SizedBox(width: 1.5),
                      Text(
                        'Upload',
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(color: tx.text),
                      ),
                    ],
                  ),
                ),
              ),
                ),
              ),
            ),
          _menu(),
          box(
            IconButton(
              key: const Key('sftpSearch'),
              tooltip: 'Search',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => setState(() => _searching = true),
            ),
            width: 47.6,
          ),
        ],
      ),
    );
  }

  Widget _menu() => SizedBox(
    width: 48,
    height: 46.1,
    child: PopupMenuButton<String>(
      key: const Key('sftpMenu'),
      onSelected: (v) {
        switch (v) {
          case 'mkdir':
            unawaited(_mkdir());
          case 'name':
            setState(() => _sort = SftpSort.name);
          case 'size':
            setState(() => _sort = SftpSort.size);
          case 'modified':
            setState(() => _sort = SftpSort.modified);
          case 'hidden':
            setState(() => _showHidden = !_showHidden);
          case 'refresh':
            unawaited(_load());
          case 'selectAll':
            setState(() => _selected.addAll([for (final e in _visible) e.name]));
          case 'invert':
            setState(() {
              final all = {for (final e in _visible) e.name};
              final next = all.difference(_selected);
              _selected
                ..clear()
                ..addAll(next);
            });
          default:
            if (v.startsWith('extra:')) {
              widget.extraActions[int.parse(v.substring(6))].onTap();
            }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'mkdir', child: TxMenuRow(Icons.create_new_folder_rounded, 'New folder')),
        const PopupMenuDivider(),
        const PopupMenuItem(
          key: Key('sftpSelectAll'),
          value: 'selectAll',
          child: TxMenuRow(Icons.select_all_rounded, 'Select all'),
        ),
        const PopupMenuItem(
          key: Key('sftpInvertSelection'),
          value: 'invert',
          child: TxMenuRow(Icons.flip_rounded, 'Invert selection'),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: 'name',
          checked: _sort == SftpSort.name,
          child: const Text('Sort by name'),
        ),
        CheckedPopupMenuItem(
          value: 'size',
          checked: _sort == SftpSort.size,
          child: const Text('Sort by size'),
        ),
        CheckedPopupMenuItem(
          value: 'modified',
          checked: _sort == SftpSort.modified,
          child: const Text('Sort by date'),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: 'hidden',
          checked: _showHidden,
          child: const Text('Show hidden files'),
        ),
        const PopupMenuItem(value: 'refresh', child: TxMenuRow(Icons.refresh_rounded, 'Refresh')),
        if (widget.extraActions.isNotEmpty) const PopupMenuDivider(),
        for (var i = 0; i < widget.extraActions.length; i++)
          PopupMenuItem(
            key: widget.extraActions[i].key,
            value: 'extra:$i',
            child: Text(widget.extraActions[i].label),
          ),
      ],
    ),
  );

  Widget _entryRow(BuildContext context, SftpEntry e) {
    final tx = context.tx;
    final theme = Theme.of(context);
    final mono = TextStyle(
      fontFamily: 'UbuntuMono',
      fontSize: 12.2,
      height: 15.6 / 12.2,
      color: tx.muted,
    );
    final perm = _perm(e);
    final date = e.modified == null ? '' : _date(e.modified!);
    return InkWell(
      key: Key('sftpEntry_${e.name}'),
      onTap: () {
        if (_selected.isNotEmpty) {
          _toggleSelect(e);
        } else if (e.isDirectory) {
          unawaited(_load(joinRemote(_path, e.name)));
        } else if (widget.onPick == null) {
          _actions(e);
        }
      },
      onLongPress: widget.onPick != null
          ? null
          : widget.onTransfer != null
          ? () => _toggleSelect(e)
          : () => _actions(e),
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7.5, 0, 9.9, 0),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: _selected.isNotEmpty
                    ? Checkbox(
                        key: Key('sftpCheck_${e.name}'),
                        value: _selected.contains(e.name),
                        onChanged: (_) => _toggleSelect(e),
                      )
                    : Icon(
                        e.isDirectory
                            ? Icons.folder_rounded
                            : e.isSymlink
                            ? Icons.link_rounded
                            : Icons.insert_drive_file_rounded,
                        size: 30,
                        color: Tx.lightGrey3,
                      ),
              ),
              const SizedBox(width: 7.5),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        if (!e.isDirectory) ...[
                          const SizedBox(width: 8),
                          Text(_size(e.size), style: mono),
                        ],
                      ],
                    ),
                    if (perm.isNotEmpty || date.isNotEmpty)
                      Row(
                        children: [
                          if (perm.isNotEmpty) ...[
                            TxLeading(Icons.lock_rounded, size: 12, color: tx.muted),
                            const SizedBox(width: 3),
                          ],
                          Expanded(child: Text(perm, style: mono)),
                          if (date.isNotEmpty) ...[
                            TxLeading(Icons.schedule_rounded, size: 12, color: tx.muted),
                            const SizedBox(width: 3),
                          ],
                          Text(date, style: mono),
                        ],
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tx = context.tx;
    final light = Theme.of(context).brightness == Brightness.light;
    final atRoot = _path == '/';
    final items = _visible;
    // Termius starts the toolbar 8.4 dp above the end of the status bar.
    final top = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: !widget.active || (atRoot && _selected.isEmpty),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selected.isNotEmpty) {
          setState(_selected.clear);
        } else if (!atRoot) {
          unawaited(_load(parentRemote(_path)));
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            SizedBox(height: top > 8.4 ? top - 8.4 : 0),
            _toolbar(context),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: light ? Tx.lightGrey7 : tx.card,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                // Crossfade between folders; a reload of the same folder keeps
                // its rows (no spinner, no flicker, scroll position kept).
                child: AnimatedSwitcher(
                  duration: txDuration(context, 200),
                  child: KeyedSubtree(
                    key: ValueKey(
                      '$_path|${_error != null}|${_loading && _entries.isEmpty}',
                    ),
                    child: _loading && _entries.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                style: TextStyle(color: scheme.error),
                              ),
                              TextButton(
                                onPressed: () => unawaited(_load()),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : items.isEmpty
                    ? const Center(child: Text('This folder is empty'))
                    : ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: items.length + (atRoot ? 0 : 1),
                        itemBuilder: (ctx, i) {
                          if (!atRoot && i == 0) {
                            return InkWell(
                              key: const Key('sftpUp'),
                              onTap: () =>
                                  unawaited(_load(parentRemote(_path))),
                              child: SizedBox(
                                height: 54.9,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    7.5,
                                    0,
                                    9.9,
                                    0,
                                  ),
                                  child: Row(
                                    children: [
                                      const SizedBox(
                                        width: 30,
                                        child: Icon(
                                          Icons.folder_rounded,
                                          size: 30,
                                          color: Tx.lightGrey3,
                                        ),
                                      ),
                                      const SizedBox(width: 7.5),
                                      Text(
                                        '..',
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w400,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }
                          return _entryRow(ctx, items[i - (atRoot ? 0 : 1)]);
                        },
                      ),
                  ),
                ),
              ),
            ),
            if (widget.onPick != null)
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    key: const Key('sftpSelectHere'),
                    onPressed: () => widget.onPick!(_path),
                    child: Text('Select $_path'),
                  ),
                ),
              ),
            if (widget.onPick == null)
              ListenableBuilder(
                listenable: _queue,
                builder: (_, _) => _QueuePanel(
                  queue: _queue,
                  open: _queueOpen,
                  onToggle: () => setState(() => _queueOpen = !_queueOpen),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Path crumbs: the last two folders, "..." for what is above them.
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onGo});
  final String path;
  final void Function(String) onGo;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    final targets = <String>[];
    var acc = '';
    for (final part in parts) {
      acc = '$acc/$part';
      targets.add(acc);
    }
    final crumbs = <(String, String, Key)>[];
    if (parts.length > 2) {
      crumbs.add((
        '...',
        targets[parts.length - 3],
        const Key('crumb_ellipsis'),
      ));
    } else {
      crumbs.add(('/', '/', const Key('crumb_root')));
    }
    for (var i = parts.length > 2 ? parts.length - 2 : 0; i < parts.length; i++) {
      crumbs.add((parts[i], targets[i], Key('crumb_${targets[i]}')));
    }
    if (parts.isEmpty) {
      // Only the root: nothing else to show.
    }
    final children = <Widget>[];
    for (var i = 0; i < crumbs.length; i++) {
      final (label, target, key) = crumbs[i];
      final current = i == crumbs.length - 1;
      if (i > 0) {
        children.add(
          SizedBox(
            width: 4,
            child: OverflowBox(
              maxWidth: 20,
              child: Icon(Icons.chevron_right_rounded, size: 20, color: tx.muted),
            ),
          ),
        );
      }
      children.add(
        InkWell(
          key: key,
          onTap: () => onGo(target),
          child: SizedBox(
            height: 46.1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Center(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w400,
                    color: current ? tx.text : tx.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(children: children),
        ),
      ),
    );
  }
}

class _QueuePanel extends StatelessWidget {
  const _QueuePanel({
    required this.queue,
    required this.open,
    required this.onToggle,
  });
  final TransferQueue queue;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    if (queue.jobs.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final active = queue.jobs.where((j) => j.active).length;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('queueHeader'),
              dense: true,
              leading: const TxLeading(Icons.swap_vert_rounded),
              title: Text(
                active > 0
                    ? '$active transfer${active == 1 ? '' : 's'} running'
                    : 'Transfers finished',
              ),
              trailing: Icon(open ? Icons.expand_more_rounded : Icons.expand_less_rounded),
              onTap: onToggle,
            ),
            if (open)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final j in queue.jobs)
                      ListenableBuilder(
                        listenable: j,
                        builder: (_, _) => ListTile(
                          key: Key('job_${j.name}'),
                          dense: true,
                          leading: TxLeading(
                            j.upload ? Icons.upload_rounded : Icons.download_rounded,
                          ),
                          title: Text(j.name),
                          subtitle: j.state == JobState.running
                              ? LinearProgressIndicator(value: j.fraction)
                              : Text(
                                  j.error ?? j.state.name,
                                  style: TextStyle(
                                    color: j.state == JobState.failed
                                        ? scheme.error
                                        : null,
                                  ),
                                ),
                          trailing: j.active
                              ? IconButton(
                                  key: Key('jobCancel_${j.name}'),
                                  tooltip: 'Cancel',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => queue.cancel(j),
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TextEditor extends StatefulWidget {
  const _TextEditor({
    required this.name,
    required this.initial,
    required this.onSave,
  });
  final String name;
  final String initial;
  final Future<void> Function(String) onSave;

  @override
  State<_TextEditor> createState() => _TextEditorState();
}

class _TextEditorState extends State<_TextEditor> {
  late final _text = TextEditingController(text: widget.initial);
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(_text.text);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  bool get _dirty => _text.text != widget.initial;

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('editorDiscard'),
        title: const Text('Discard changes?'),
        content: Text('${widget.name} has unsaved changes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            key: const Key('editorDiscardYes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _text,
    builder: (context, _) => PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmDiscard());
      },
      child: _scaffold(context),
    ),
  );

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.name),
      actions: [
        TextButton(
          key: const Key('editorSave'),
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    ),
    body: Padding(
      padding: const EdgeInsets.all(8),
      child: TextField(
        controller: _text,
        expands: true,
        maxLines: null,
        minLines: null,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: const InputDecoration(border: InputBorder.none),
      ),
    ),
  );
}

String _size(int b) {
  if (b < 1024) return b == 1 ? '1 byte' : '$b bytes';
  if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1073741824) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${(b / 1073741824).toStringAsFixed(2)} GB';
}

/// `11/29/26 10:14 AM`
String _date(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.month.toString().padLeft(2, '0')}/'
      '${d.day.toString().padLeft(2, '0')}/'
      '${(d.year % 100).toString().padLeft(2, '0')} '
      '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}
