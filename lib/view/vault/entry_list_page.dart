import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_action_sheet.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/ui/widgets/b_chip.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_input.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';

/// One row of an [EntryListPage].
class ListEntry {
  const ListEntry({
    required this.id,
    required this.title,
    required this.leading,
    this.subtitle,
    this.subtitleIcon,
    this.section,
    this.searchText = '',
    this.tags = const [],
    this.updatedAt = 0,
    this.trailing,
    this.mono = false,
    this.onOpen,
    this.onEdit,
    this.delete,
    this.restore,
    this.skipConfirmWhenAllowed = false,
    this.data,
  });

  final String id;
  final String title;
  final String? subtitle;
  final IconData? subtitleIcon;
  final Widget leading;

  /// Rows are grouped under a header per distinct section, in first-seen order.
  final String? section;

  /// Extra text matched by the search box (title is always matched).
  final String searchText;

  /// Shown as filter chips above the list when any row has tags.
  final List<String> tags;
  final int updatedAt;
  final Widget? trailing;

  /// Title in mono (hostnames, addresses).
  final bool mono;

  /// Tap (outside selection mode).
  final void Function(BuildContext context)? onOpen;

  /// The "Edit" action of the selection bar.
  final void Function(BuildContext context)? onEdit;

  /// Moves the record to Recently deleted. Null rows cannot be deleted.
  final Future<void> Function()? delete;

  /// Brings the record back from Recently deleted (the snackbar's Undo).
  final Future<void> Function()? restore;

  /// Hosts and snippets: the delete confirmation can be switched off in
  /// Settings because Undo covers it. Keys, identities and the rest always
  /// confirm.
  final bool skipConfirmWhenAllowed;

  /// Anything the page owner wants back in [EntryListPage.moreActions].
  final Object? data;
}

class MenuAction {
  const MenuAction(this.label, this.onTap, {this.icon});

  final String label;
  final IconData? icon;
  final void Function(BuildContext context, List<ListEntry> selected) onTap;
}

enum EntrySort {
  az('A-z'),
  za('Z-a'),
  newest('Newest to oldest'),
  oldest('Oldest to newest');

  const EntrySort(this.label);
  final String label;
}

/// The one list pattern of the app: search that morphs the app bar, sort
/// popup, FAB with a bottom sheet, long-press multi-select with a contextual
/// bar, empty state. Delete moves to Recently deleted.
class EntryListPage extends StatefulWidget {
  const EntryListPage({
    super.key,
    required this.title,
    required this.entries,
    required this.changes,
    required this.empty,
    this.fabItems,
    this.onAdd,
    this.moreActions,
    this.searchHint = 'Search',
    this.deleteNoun = 'item',
    this.deleteMany,
    this.showBack = true,
    this.backLabel = 'Vault',
  });

  final String title;

  /// Current rows. Called again after every event of [changes].
  final List<ListEntry> Function() entries;
  final List<Stream<Object?>> changes;
  final Widget Function(BuildContext context) empty;
  final List<BSheetItem> Function(BuildContext context)? fabItems;

  /// Single create action: the FAB runs it directly instead of opening a sheet.
  final void Function(BuildContext context)? onAdd;
  final List<MenuAction> Function(List<ListEntry> selected)? moreActions;
  final String searchHint;
  final String deleteNoun;

  /// Removes several rows by id in one go (one store write). Without it,
  /// each row's own [ListEntry.delete] runs in turn.
  final Future<void> Function(List<String> ids)? deleteMany;
  final bool showBack;

  /// Text next to the back arrow: the title of the page that pushed this one.
  final String backLabel;

  @override
  State<EntryListPage> createState() => _EntryListPageState();
}

class _EntryListPageState extends State<EntryListPage> {
  final _search = TextEditingController();
  final _subs = <StreamSubscription<Object?>>[];
  late List<ListEntry> _entries = widget.entries();
  var _searching = false;
  var _sort = EntrySort.az;
  final _selected = <String>{};
  String? _tag;

  @override
  void initState() {
    super.initState();
    for (final s in widget.changes) {
      _subs.add(
        s.listen((_) {
          if (mounted) {
            setState(() {
              _entries = widget.entries();
              _selected.removeWhere((id) => !_entries.any((e) => e.id == id));
            });
          }
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _search.dispose();
    super.dispose();
  }

  bool get _selecting => _selected.isNotEmpty;

  // Derived data is cached per entries list: lower-cased search keys and tags
  // once per change, the sorted view once per (query, tag, sort).
  List<ListEntry>? _derivedFor;
  List<String> _tagsCache = const [];
  List<(ListEntry, String, String)> _keys = const [];
  List<String?> _sectionOrder = const [];

  void _derive() {
    if (identical(_derivedFor, _entries)) return;
    _derivedFor = _entries;
    _visibleKey = null;
    _sectionsFor = null;
    // Section order follows the entry list (Groups before Hosts), whatever
    // the sort order inside each section is.
    _sectionOrder = {for (final e in _entries) e.section}.toList();
    _tagsCache = {for (final e in _entries) ...e.tags}.toList()..sort();
    _keys = [
      for (final e in _entries)
        (e, e.title.toLowerCase(), e.searchText.toLowerCase()),
    ];
  }

  List<String> get _allTags {
    _derive();
    return _tagsCache;
  }

  (String, String?, EntrySort)? _visibleKey;
  List<ListEntry> _visibleCache = const [];

  List<ListEntry> get _visible {
    _derive();
    final q = _search.text.trim().toLowerCase();
    final tag = _tagsCache.contains(_tag) ? _tag : null;
    final key = (q, tag, _sort);
    if (_visibleKey == key) return _visibleCache;
    _visibleKey = key;
    final list = [
      for (final k in _keys)
        if ((tag == null || k.$1.tags.contains(tag)) &&
            (q.isEmpty || k.$2.contains(q) || k.$3.contains(q)))
          k,
    ];
    int byTitle((ListEntry, String, String) a, (ListEntry, String, String) b) =>
        a.$2.compareTo(b.$2);
    switch (_sort) {
      case EntrySort.az:
        list.sort(byTitle);
      case EntrySort.za:
        list.sort((a, b) => byTitle(b, a));
      case EntrySort.newest:
        list.sort((a, b) => b.$1.updatedAt.compareTo(a.$1.updatedAt));
      case EntrySort.oldest:
        list.sort((a, b) => a.$1.updatedAt.compareTo(b.$1.updatedAt));
    }
    return _visibleCache = [for (final k in list) k.$1];
  }

  // Visible rows grouped by section, rebuilt only when the visible list is.
  List<ListEntry>? _sectionsFor;
  List<(String?, List<ListEntry>)> _sectionsCache = const [];

  List<(String?, List<ListEntry>)> get _sections {
    final visible = _visible;
    if (identical(_sectionsFor, visible)) return _sectionsCache;
    _sectionsFor = visible;
    final by = <String?, List<ListEntry>>{
      for (final name in _sectionOrder) name: <ListEntry>[],
    };
    for (final e in visible) {
      by.putIfAbsent(e.section, () => []).add(e);
    }
    return _sectionsCache = [
      for (final s in by.entries)
        if (s.value.isNotEmpty) (s.key, s.value),
    ];
  }

  void _toggle(ListEntry e) => setState(() {
    if (!_selected.add(e.id)) {
      _selected.remove(e.id);
    }
  });

  Future<void> _deleteSelected() async {
    final chosen = [
      for (final e in _entries)
        if (_selected.contains(e.id) && e.delete != null) e,
    ];
    if (chosen.isEmpty) {
      return;
    }
    final n = chosen.length;
    final noun = n == 1 ? widget.deleteNoun : '${widget.deleteNoun}s';
    final skip =
        !AppPreferences.instance.confirmDelete &&
        chosen.every((e) => e.skipConfirmWhenAllowed);
    final ok = skip
        ? true
        : await showBDialog<bool>(
            context: context,
            builder: (context) => BDialog(
              title: Text('Remove $n $noun?'),
              content: const Text(
                'They go to Recently deleted, where you can restore them for 90 days.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  key: const Key('confirmDelete'),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Remove'),
                ),
              ],
            ),
          );
    if (ok != true) {
      return;
    }
    final many = widget.deleteMany;
    if (many != null) {
      await many([for (final e in chosen) e.id]);
    } else {
      for (final e in chosen) {
        await e.delete!();
      }
    }
    if (!mounted) {
      return;
    }
    setState(_selected.clear);
    final restorable = [
      for (final e in chosen)
        if (e.restore != null) e.restore!,
    ];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Moved $n $noun to Recently deleted'),
        action: restorable.isEmpty
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  for (final r in restorable) {
                    await r();
                  }
                },
              ),
      ),
    );
  }

  PreferredSizeWidget _appBar(BuildContext context) {
    if (_selecting) {
      final chosen = [
        for (final e in _entries)
          if (_selected.contains(e.id)) e,
      ];
      final more = widget.moreActions?.call(chosen) ?? const <MenuAction>[];
      return AppBar(
        key: const Key('selectionBar'),
        leading: IconButton(
          tooltip: 'Clear selection',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => setState(_selected.clear),
        ),
        title: Text('${_selected.length} selected'),
        actions: [
          if (chosen.length == 1 && chosen.first.onEdit != null)
            IconButton(
              key: const Key('selectionEdit'),
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => chosen.first.onEdit!(context),
            ),
          IconButton(
            key: const Key('selectionDelete'),
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: _deleteSelected,
          ),
          PopupMenuButton<int>(
            key: const Key('selectionMore'),
            tooltip: 'More',
            onSelected: (i) {
              if (i < 0) {
                setState(() => _selected.addAll(_visible.map((e) => e.id)));
              } else {
                more[i].onTap(context, chosen);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: -1,
                child: BMenuRow(Icons.select_all_rounded, 'Select all'),
              ),
              for (var i = 0; i < more.length; i++)
                PopupMenuItem(value: i, child: Text(more[i].label)),
            ],
          ),
        ],
      );
    }
    if (_searching) {
      return AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpace.screen,
        title: BInput(
          key: const Key('listSearch'),
          controller: _search,
          autofocus: true,
          hintText: widget.searchHint,
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
          suffix: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close search',
            onPressed: () => setState(() {
              _searching = false;
              _search.clear();
            }),
          ),
        ),
      );
    }
    final b = context.b;
    return AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: widget.showBack
          ? BBackLabel.leadingWidth(context, widget.backLabel)
          : null,
      leading: widget.showBack ? BBackLabel(widget.backLabel) : null,
      title: Text(widget.title),
      actions: [
        IconButton(
          key: const Key('searchButton'),
          tooltip: 'Search',
          icon: const Icon(Icons.search_rounded),
          onPressed: () => setState(() => _searching = true),
        ),
        PopupMenuButton<EntrySort>(
          key: const Key('sortButton'),
          tooltip: 'Sort',
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          itemBuilder: (context) => [
            for (final s in EntrySort.values)
              CheckedPopupMenuItem(
                value: s,
                checked: s == _sort,
                child: Text(s.label),
              ),
          ],
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 20.2,
                height: 20.2,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: b.fg,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Text(
                  'Az',
                  style: TextStyle(
                    color: b.bg,
                    fontFamily: AppFont.mono,
                    fontWeight: FontWeight.w600,
                    fontSize: 10,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final fab = widget.fabItems;
    return PopScope(
      canPop: !_selecting && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        setState(() {
          if (_selecting) {
            _selected.clear();
          } else {
            _searching = false;
            _search.clear();
          }
        });
      },
      child: Scaffold(
        appBar: _appBar(context),
        floatingActionButton:
            (fab == null && widget.onAdd == null) || _selecting
            ? null
            : FloatingActionButton(
                key: const Key('fab'),
                tooltip: 'Add',
                onPressed: () => widget.onAdd != null
                    ? widget.onAdd!(context)
                    : showBActionSheet(context, fab!(context)),
                child: const Icon(Icons.add_rounded),
              ),
        body: _entries.isEmpty
            ? widget.empty(context)
            : Column(
                children: [
                  _tagChips(),
                  Expanded(
                    child: _visible.isEmpty
                        ? const BEmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No matches',
                            text: 'Nothing matches your search.',
                          )
                        : _list(context, _sections),
                  ),
                ],
              ),
      ),
    );
  }

  /// One chip per existing tag; tapping filters the list, tapping again
  /// clears it. Nothing is drawn when no row has tags.
  Widget _tagChips() {
    final tags = _allTags;
    if (tags.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: AppSize.hit,
      child: ListView.builder(
        key: const Key('tagChips'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
        itemCount: tags.length,
        itemBuilder: (context, i) {
          final t = tags[i];
          return Padding(
            padding: const EdgeInsets.only(right: AppSpace.s8),
            child: BChip(
              t,
              key: Key('tagChip_$t'),
              selected: _tag == t,
              onTap: () => setState(() => _tag = _tag == t ? null : t),
            ),
          );
        },
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<(String?, List<ListEntry>)> sections,
  ) {
    // Two-line rows: title + subtitle grow with the text scale so nothing clips.
    final extent = math.max(
      AppSize.hit + AppSpace.s8,
      2 * AppSpace.rowV + 1 + MediaQuery.textScalerOf(context).scale(20 + 18.2),
    );
    return CustomScrollView(
      slivers: [
        for (final s in sections) ...[
          if (s.$1 != null)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
              sliver: SliverToBoxAdapter(child: BSectionHeader(s.$1!)),
            )
          else
            const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s8)),
          SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 460,
              mainAxisExtent: extent,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => _row(context, s.$2[i]),
              childCount: s.$2.length,
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }

  Widget _row(BuildContext context, ListEntry e) {
    final selected = _selected.contains(e.id);
    final b = context.b;
    return BRow(
      key: Key('entry_${e.id}'),
      leading: selected
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: b.accentFill,
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: SizedBox.square(
                dimension: AppSize.rowIcon,
                child: Icon(Icons.check_rounded, color: b.accentInk, size: 18),
              ),
            )
          : e.leading,
      title: e.title,
      mono: e.mono,
      subtitle: e.subtitle,
      trailing: e.trailing,
      selected: selected,
      selectable: _selecting,
      onTap: () {
        if (_selecting) {
          _toggle(e);
        } else {
          e.onOpen?.call(context);
        }
      },
      onLongPress: () => _toggle(e),
    );
  }
}
