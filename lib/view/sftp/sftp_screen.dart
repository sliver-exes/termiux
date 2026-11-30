import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/download_sink.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';

enum SftpSort { name, size, modified }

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

  /// Extra app-bar buttons (the SFTP tabs screen adds dual-pane/transfers).
  final List<Widget> extraActions;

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
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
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

  List<SftpEntry> get _visible {
    final list = [
      for (final e in _entries)
        if (_showHidden || !e.name.startsWith('.')) e,
    ];
    list.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return switch (_sort) {
        SftpSort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        SftpSort.size => b.size.compareTo(a.size),
        SftpSort.modified => (b.modified ?? DateTime(0)).compareTo(
          a.modified ?? DateTime(0),
        ),
      };
    });
    return list;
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
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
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
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        Widget tile(IconData icon, String label, VoidCallback f) => ListTile(
          key: Key('action_$label'),
          leading: Icon(icon),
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
                  title: Text(
                    e.name,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  subtitle: Text(_perm(e)),
                ),
                if (!e.isDirectory) ...[
                  tile(
                    Icons.download,
                    'Download',
                    () => unawaited(_download(e)),
                  ),
                  if (e.size <= 262144)
                    tile(Icons.edit_note, 'Edit', () => unawaited(_edit(e))),
                ],
                tile(
                  Icons.drive_file_rename_outline,
                  'Rename',
                  () => unawaited(_rename(e)),
                ),
                tile(
                  Icons.lock_outline,
                  'Permissions',
                  () => unawaited(_chmod(e)),
                ),
                tile(
                  Icons.delete_outline,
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

  String _perm(SftpEntry e) =>
      e.permissions == null ? '' : (e.permissions! & 0x1ff).toRadixString(8);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final atRoot = _path == '/';
    final items = _visible;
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
        appBar: AppBar(
          leading: _selected.isEmpty
              ? null
              : IconButton(
                  key: const Key('sftpClearSelection'),
                  tooltip: 'Clear selection',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear),
                ),
          title: Text(
            _selected.isEmpty ? widget.title : '${_selected.length} selected',
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(40),
            child: _Breadcrumb(path: _path, onGo: (d) => unawaited(_load(d))),
          ),
          actions: [
            if (_selected.isNotEmpty && widget.onTransfer != null)
              TextButton.icon(
                key: const Key('sftpTransferTo'),
                onPressed: () => unawaited(_transferSelected()),
                icon: const Icon(Icons.drive_file_move_outline),
                label: const Text('Transfer to…'),
              ),
            ...widget.extraActions,
            PopupMenuButton<String>(
              key: const Key('sftpMenu'),
              onSelected: (v) {
                switch (v) {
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
                }
              },
              itemBuilder: (_) => [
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
                const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: _loading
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
                      itemCount: items.length + (atRoot ? 0 : 1),
                      itemBuilder: (ctx, i) {
                        if (!atRoot && i == 0) {
                          return ListTile(
                            key: const Key('sftpUp'),
                            leading: const Icon(Icons.arrow_upward),
                            title: const Text('..'),
                            onTap: () => unawaited(_load(parentRemote(_path))),
                          );
                        }
                        final e = items[i - (atRoot ? 0 : 1)];
                        return ListTile(
                          key: Key('sftpEntry_${e.name}'),
                          leading: _selected.isNotEmpty
                              ? Checkbox(
                                  key: Key('sftpCheck_${e.name}'),
                                  value: _selected.contains(e.name),
                                  onChanged: (_) => _toggleSelect(e),
                                )
                              : Icon(
                                  e.isDirectory
                                      ? Icons.folder
                                      : e.isSymlink
                                      ? Icons.link
                                      : Icons.insert_drive_file_outlined,
                                  color: e.isDirectory ? scheme.primary : null,
                                ),
                          title: Text(e.name),
                          subtitle: Text(
                            [
                              if (!e.isDirectory) _size(e.size),
                              if (e.modified != null) _date(e.modified!),
                              if (e.permissions != null) _perm(e),
                            ].join('  ·  '),
                          ),
                          trailing: widget.onPick != null
                              ? null
                              : IconButton(
                                  key: Key('sftpMore_${e.name}'),
                                  icon: const Icon(Icons.more_vert),
                                  onPressed: () => _actions(e),
                                ),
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
                        );
                      },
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
        floatingActionButton: widget.onPick != null
            ? FloatingActionButton.small(
                key: const Key('sftpMkdir'),
                tooltip: 'New folder',
                onPressed: _mkdir,
                child: const Icon(Icons.create_new_folder_outlined),
              )
            : _Fab(onUpload: _upload, onMkdir: _mkdir),
      ),
    );
  }
}

class _Fab extends StatelessWidget {
  const _Fab({required this.onUpload, required this.onMkdir});
  final VoidCallback onUpload;
  final VoidCallback onMkdir;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      FloatingActionButton.small(
        key: const Key('sftpMkdir'),
        heroTag: null,
        tooltip: 'New folder',
        onPressed: onMkdir,
        child: const Icon(Icons.create_new_folder_outlined),
      ),
      const SizedBox(height: 8),
      FloatingActionButton(
        key: const Key('sftpUpload'),
        heroTag: null,
        tooltip: 'Upload files',
        onPressed: onUpload,
        child: const Icon(Icons.upload_file),
      ),
    ],
  );
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onGo});
  final String path;
  final void Function(String) onGo;

  @override
  Widget build(BuildContext context) {
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    var acc = '';
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          TextButton(
            key: const Key('crumb_root'),
            onPressed: () => onGo('/'),
            child: const Text('/'),
          ),
          for (final part in parts)
            Builder(
              builder: (_) {
                acc = '$acc/$part';
                final target = acc;
                return TextButton(
                  key: Key('crumb_$target'),
                  onPressed: () => onGo(target),
                  child: Text('$part /'),
                );
              },
            ),
        ],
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
              leading: const Icon(Icons.swap_vert),
              title: Text(
                active > 0
                    ? '$active transfer${active == 1 ? '' : 's'} running'
                    : 'Transfers finished',
              ),
              trailing: Icon(open ? Icons.expand_more : Icons.expand_less),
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
                          leading: Icon(
                            j.upload ? Icons.upload : Icons.download,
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
                                  icon: const Icon(Icons.close),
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

  @override
  Widget build(BuildContext context) => Scaffold(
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
  if (b < 1024) return '$b B';
  if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1073741824) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${(b / 1073741824).toStringAsFixed(2)} GB';
}

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
