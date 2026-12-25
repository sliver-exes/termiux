import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/transitions.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/view/sftp/download_sink.dart';
import 'package:termiux/view/sftp/sftp_breadcrumb.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/sftp_queue_panel.dart';
import 'package:termiux/view/sftp/sftp_text_editor.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';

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

/// What to do with an upload whose name is already taken.
enum _Clash { replace, keepBoth, skip }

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
  String? _failedPath;
  int _loadSeq = 0;
  SftpSort _sort = SftpSort.name;
  bool _showHidden = false;
  bool _queueOpen = false;
  bool _searching = false;
  final _search = TextEditingController();

  /// Selected entry names. Replaced (never mutated) so listeners see changes;
  /// only the toolbar and the list rebuild on a change.
  final ValueNotifier<Set<String>> _sel = ValueNotifier(const {});
  Set<String> get _selected => _sel.value;

  /// Lower-cased search text; the list alone listens to it.
  final ValueNotifier<String> _query = ValueNotifier('');

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _search.dispose();
    _sel.dispose();
    _query.dispose();
    for (final j in _queue.jobs) {
      if (j.active) _queue.cancel(j);
    }
    _queue.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    _path = widget.initialPath ?? await _ops.home();
    if (!mounted) return;
    await _load();
  }

  Future<void> _load([String? path]) async {
    if (!mounted) return;
    final target = path ?? _path;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.client.list(target);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _path = target;
        _failedPath = null;
        _entries = list;
        _loading = false;
      });
      _clearSel();
      widget.onPathChanged?.call(target);
    } on Object catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = '$e';
        _failedPath = target;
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
    final q = _query.value;
    final key = (_entries, _sort, _showHidden, q);
    if (_visibleKey case (
      final List<SftpEntry> e,
      final SftpSort s,
      final bool h,
      final String t,
    ) when identical(e, _entries) && s == _sort && h == _showHidden && t == q) {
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

  void _toggleSelect(SftpEntry e) {
    final next = {..._selected};
    if (!next.remove(e.name)) next.add(e.name);
    _sel.value = next;
  }

  void _clearSel() {
    if (_selected.isNotEmpty) _sel.value = const {};
  }

  Future<void> _transferSelected() async {
    final cb = widget.onTransfer;
    if (cb == null || _selected.isEmpty) return;
    final picked = [
      for (final e in _entries)
        if (_selected.contains(e.name)) e,
    ];
    await cb(picked, _path);
    if (mounted) _clearSel();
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
    return showBDialog<String>(
      context: context,
      builder: (ctx) => BDialog(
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
    final ok = await showBDialog<bool>(
      context: context,
      builder: (ctx) => BDialog(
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
      var saved = false;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SftpTextEditor(
            name: e.name,
            initial: text,
            onSave: (t) async {
              await _ops.writeText(full, t);
              saved = true;
            },
          ),
        ),
      );
      if (saved) unawaited(_load());
    } on Object catch (err) {
      if (mounted) _toast('$err');
    }
  }

  Future<void> _upload() async {
    final files = await widget.localIo.pickUploads();
    if (!mounted) return;
    final taken = {for (final e in _entries) e.name};
    var queued = 0;
    for (final local in files) {
      var name = p.basename(local);
      if (taken.contains(name)) {
        if (!mounted) return;
        final existing = _entries.where((e) => e.name == name).firstOrNull;
        final choice = await _askClash(name, existing?.isDirectory ?? false);
        if (!mounted) return;
        if (choice == null || choice == _Clash.skip) continue;
        if (choice == _Clash.keepBoth) name = uniqueName(name, taken);
      }
      taken.add(name);
      final remote = joinRemote(_path, name);
      _queue.add(
        TransferJob(
          name: name,
          upload: true,
          run: (cancel) => _ops.upload(local, remote, cancel),
        ),
      );
      queued++;
    }
    if (queued > 0 && mounted) setState(() => _queueOpen = true);
  }

  Future<_Clash?> _askClash(String name, bool isDirectory) {
    return showBDialog<_Clash>(
      context: context,
      builder: (ctx) => BDialog(
        title: Text('$name already exists'),
        content: Text(
          isDirectory
              ? 'A folder with this name is in this folder.'
              : 'A file with this name is in this folder.',
        ),
        actions: [
          TextButton(
            key: const Key('clashSkip'),
            onPressed: () => Navigator.pop(ctx, _Clash.skip),
            child: const Text('Skip'),
          ),
          TextButton(
            key: const Key('clashKeepBoth'),
            onPressed: () => Navigator.pop(ctx, _Clash.keepBoth),
            child: const Text('Keep both'),
          ),
          if (!isDirectory)
            FilledButton(
              key: const Key('clashReplace'),
              onPressed: () => Navigator.pop(ctx, _Clash.replace),
              child: const Text('Replace'),
            ),
        ],
      ),
    );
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
    if (target == null || !mounted) return;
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
    showBSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        Widget tile(IconData icon, String label, VoidCallback f) => ListTile(
          key: Key('action_$label'),
          leading: BLeadingIcon(icon),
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
                  leading: BLeadingIcon(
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
                    tile(
                      Icons.edit_note_rounded,
                      'Edit',
                      () => unawaited(_edit(e)),
                    ),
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

  Widget _toolbar(BuildContext context) => ValueListenableBuilder<Set<String>>(
    valueListenable: _sel,
    builder: (ctx, _, _) => _toolbarBody(ctx),
  );

  Widget _toolbarBody(BuildContext context) {
    final picking = widget.onPick != null;
    final scaler = MediaQuery.textScalerOf(context);
    final h = scaler.scale(AppSize.hit);
    final compact =
        scaler.scale(1) > 1.3 || MediaQuery.sizeOf(context).width < 400;
    Widget box(Widget child, {double width = 48}) => SizedBox(
      width: width,
      height: h,
      child: Center(child: child),
    );
    if (_selected.isNotEmpty) {
      return SizedBox(
        height: h,
        child: Row(
          children: [
            IconButton(
              key: const Key('sftpClearSelection'),
              tooltip: 'Clear selection',
              icon: const Icon(Icons.close_rounded),
              onPressed: _clearSel,
            ),
            Expanded(
              child: Text(
                '${_selected.length} selected',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (widget.onTransfer != null && compact)
              IconButton(
                key: const Key('sftpTransferTo'),
                tooltip: 'Transfer to…',
                onPressed: () => unawaited(_transferSelected()),
                icon: const Icon(Icons.drive_file_move_rounded),
              )
            else if (widget.onTransfer != null)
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
        height: h,
        child: Row(
          children: [
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('sftpSearchField'),
                controller: _search,
                autofocus: true,
                onChanged: (v) => _query.value = v.toLowerCase(),
                decoration: const InputDecoration(
                  hintText: 'Search in this folder',
                  isDense: true,
                ),
              ),
            ),
            box(
              IconButton(
                key: const Key('sftpSearchClose'),
                tooltip: 'Close search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  _query.value = '';
                  setState(() => _searching = false);
                },
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: h,
      child: Row(
        children: [
          Expanded(
            child: SftpBreadcrumb(
              path: _path,
              onGo: (d) => unawaited(_load(d)),
            ),
          ),
          if (!picking && compact)
            box(
              IconButton(
                key: const Key('sftpUpload'),
                tooltip: 'Upload',
                onPressed: _upload,
                icon: const Icon(Icons.file_upload_outlined),
              ),
            )
          else if (!picking)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: h,
                child: Center(
                  child: OutlinedButton.icon(
                    key: const Key('sftpUpload'),
                    onPressed: _upload,
                    icon: const Icon(Icons.file_upload_outlined, size: 16),
                    label: const Text('Upload', maxLines: 1),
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
            width: 48,
          ),
        ],
      ),
    );
  }

  Widget _menu() => SizedBox(
    width: 48,
    height: MediaQuery.textScalerOf(context).scale(AppSize.hit),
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
            _sel.value = {..._selected, for (final e in _visible) e.name};
          case 'invert':
            _sel.value = {
              for (final e in _visible) e.name,
            }.difference(_selected);
          default:
            if (v.startsWith('extra:')) {
              widget.extraActions[int.parse(v.substring(6))].onTap();
            }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'mkdir',
          child: BMenuRow(Icons.create_new_folder_rounded, 'New folder'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          key: Key('sftpSelectAll'),
          value: 'selectAll',
          child: BMenuRow(Icons.select_all_rounded, 'Select all'),
        ),
        const PopupMenuItem(
          key: Key('sftpInvertSelection'),
          value: 'invert',
          child: BMenuRow(Icons.flip_rounded, 'Invert selection'),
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
        const PopupMenuItem(
          value: 'refresh',
          child: BMenuRow(Icons.refresh_rounded, 'Refresh'),
        ),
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

  static const _rowHeight = 56.0;

  Widget _entryRow(BuildContext context, SftpEntry e) {
    final b = context.b;
    final theme = Theme.of(context).textTheme;
    final mono = TextStyle(
      fontFamily: AppFont.mono,
      fontSize: 11,
      height: 14 / 11,
      color: b.fg3Text,
    );
    final perm = _perm(e);
    final date = e.modified == null ? '' : _date(e.modified!);
    final picked = _selected.contains(e.name);
    return Semantics(
      selected: picked,
      onLongPressHint: widget.onPick == null && widget.onTransfer != null
          ? 'Select'
          : null,
      child: InkWell(
        key: Key('sftpEntry_${e.name}'),
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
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
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: picked ? b.accentSoft : null,
            border: Border(bottom: BorderSide(color: b.line)),
          ),
          child: SizedBox(
            height: _rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
              child: Row(
                children: [
                  SizedBox(
                    width: AppSize.rowIcon,
                    child: _selected.isNotEmpty
                        ? ExcludeSemantics(
                            child: Checkbox(
                              key: Key('sftpCheck_${e.name}'),
                              value: picked,
                              onChanged: (_) => _toggleSelect(e),
                            ),
                          )
                        : Icon(
                            e.isDirectory
                                ? Icons.folder_rounded
                                : e.isSymlink
                                ? Icons.link_rounded
                                : Icons.insert_drive_file_rounded,
                            size: 22,
                            color: e.isDirectory ? b.accentText : b.fg2,
                          ),
                  ),
                  const SizedBox(width: AppSpace.s12),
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
                                style: theme.titleMedium!.copyWith(
                                  color: b.fg,
                                  fontFamily: AppFont.mono,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (!e.isDirectory) ...[
                              const SizedBox(width: AppSpace.s8),
                              Text(_size(e.size), style: mono),
                            ],
                          ],
                        ),
                        if (perm.isNotEmpty || date.isNotEmpty)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  perm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mono,
                                ),
                              ),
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
        ),
      ),
    );
  }

  Widget _upRow(BuildContext context) {
    final b = context.b;
    return InkWell(
      key: const Key('sftpUp'),
      splashFactory: NoSplash.splashFactory,
      highlightColor: b.surf2,
      onTap: () => unawaited(_load(parentRemote(_path))),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: b.line)),
        ),
        child: SizedBox(
          height: _rowHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
            child: Row(
              children: [
                SizedBox(
                  width: AppSize.rowIcon,
                  child: Icon(
                    Icons.folder_rounded,
                    size: 22,
                    color: b.accentText,
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Text(
                  '..',
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    color: b.fg,
                    fontFamily: AppFont.mono,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The rows. Listens to selection and search itself, so a tick of either
  /// rebuilds only this subtree.
  Widget _listBody(bool atRoot) => ListenableBuilder(
    listenable: Listenable.merge([_sel, _query]),
    builder: (ctx, _) {
      final items = _visible;
      if (items.isEmpty) {
        if (_query.value.isNotEmpty) {
          return const BEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matches',
            text: '',
          );
        }
        if (_entries.isNotEmpty && !_showHidden) {
          return BEmptyState(
            icon: Icons.visibility_off_rounded,
            title: 'Only hidden files here',
            text: '',
            actionLabel: 'Show hidden',
            onAction: () => setState(() => _showHidden = true),
          );
        }
        return const BEmptyState(
          icon: Icons.folder_open_rounded,
          title: 'This folder is empty',
          text: '',
        );
      }
      final up = atRoot ? 0 : 1;
      return ListView.builder(
        padding: EdgeInsets.zero,
        // The tight extent wins over each row's own height; it grows with
        // the text scale so two-line rows never overflow.
        itemExtent: MediaQuery.textScalerOf(ctx).scale(_rowHeight),
        itemCount: items.length + up,
        itemBuilder: (ctx, i) {
          if (up == 1 && i == 0) return _upRow(ctx);
          return _entryRow(ctx, items[i - up]);
        },
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = context.b;
    final atRoot = _path == '/';
    final top = MediaQuery.paddingOf(context).top;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _sel,
      builder: (context, sel, child) => PopScope(
        canPop: !widget.active || (atRoot && sel.isEmpty),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_selected.isNotEmpty) {
            _clearSel();
          } else if (!atRoot) {
            unawaited(_load(parentRemote(_path)));
          }
        },
        child: child!,
      ),
      child: Scaffold(
        body: Column(
          children: [
            SizedBox(height: top > 8.4 ? top - 8.4 : 0),
            _toolbar(context),
            Divider(height: 1, thickness: 1, color: b.line),
            Expanded(
              // Crossfade between folders; a reload of the same folder keeps
              // its rows (no spinner, no flicker, scroll position kept).
              child: AnimatedSwitcher(
                duration: motionDuration(context, 150),
                child: KeyedSubtree(
                  key: ValueKey(
                    '$_path|${_error != null}|${_loading && _entries.isEmpty}',
                  ),
                  child: _loading && _entries.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.s24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _error!,
                                  style: TextStyle(color: scheme.error),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      unawaited(_load(_failedPath)),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _listBody(atRoot),
                ),
              ),
            ),
            if (widget.onPick != null)
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s12),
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
                builder: (_, _) => SftpQueuePanel(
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
