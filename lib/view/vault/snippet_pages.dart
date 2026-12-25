import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Saved commands (Vault > Snippets).
class SnippetsPage extends StatelessWidget {
  const SnippetsPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    return EntryListPage(
      title: 'Snippets',
      showBack: showBack,
      deleteNoun: 'snippet',
      deleteMany: s.store.deleteAll,
      searchHint: 'Search snippets',
      entries: () => [
        for (final sn in s.snippets.list())
          ListEntry(
            id: sn.id,
            title: sn.label,
            subtitle: sn.command.split('\n').first,
            subtitleIcon: Icons.code_rounded,
            searchText: '${sn.command} ${sn.tags.join(' ')}',
            leading: const BIconTile(icon: Icons.data_object_rounded),
            updatedAt: s.store.get(sn.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, SnippetEditor(snippet: sn)),
            onEdit: (ctx) => pushPage<void>(ctx, SnippetEditor(snippet: sn)),
            delete: () => s.snippets.delete(sn.id),
            restore: () => s.store.restore(sn.id),
            skipConfirmWhenAllowed: true,
          ),
      ],
      changes: [s.snippets.watch()],
      onAdd: (ctx) => pushPage<void>(ctx, const SnippetEditor()),
      empty: (ctx) => const BEmptyState(
        icon: Icons.data_object_rounded,
        title: 'Create snippet',
        text:
            'Save your most used commands as snippets to reuse them in one click.',
      ),
    );
  }
}

class SnippetEditor extends StatefulWidget {
  const SnippetEditor({super.key, this.snippet});

  final Snippet? snippet;

  @override
  State<SnippetEditor> createState() => _SnippetEditorState();
}

class _SnippetEditorState extends State<SnippetEditor>
    with SaveGuard<SnippetEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.snippet?.label);
  late final _command = TextEditingController(text: widget.snippet?.command);
  late final _tags = TextEditingController(
    text: widget.snippet?.tags.join(', '),
  );

  @override
  void dispose() {
    for (final c in [_label, _command, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    await Services.instance.snippets.save(
      Snippet(
        id: widget.snippet?.id ?? '',
        label: _label.text.trim(),
        command: _command.text,
        tags: [
          for (final t in _tags.text.split(','))
            if (t.trim().isNotEmpty) t.trim(),
        ],
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => guardPop(_editor(context));

  Widget _editor(BuildContext context) {
    String? required(String? v) =>
        v == null || v.trim().isEmpty ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.snippet == null ? 'New snippet' : 'Edit snippet'),
        actions: [
          IconButton(
            key: const Key('saveSnippet'),
            tooltip: 'Save',
            icon: const Icon(Icons.check_rounded),
            onPressed: saving ? null : () => guardedSave(_save),
          ),
        ],
      ),
      body: PageFrame(
        child: Form(
          key: _form,
          onChanged: markEdited,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EditorSection(
                children: [
                  TextFormField(
                    key: const Key('snippetLabel'),
                    controller: _label,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: required,
                  ),
                  TextFormField(
                    key: const Key('snippetCommand'),
                    controller: _command,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    minLines: 4,
                    maxLines: 12,
                    style: const TextStyle(
                      fontFamily: AppFont.mono,
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Command',
                      alignLabelWithHint: true,
                    ),
                    validator: required,
                  ),
                  TextFormField(
                    controller: _tags,
                    decoration: const InputDecoration(
                      labelText: 'Tags',
                      helperText: 'Separate with commas',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
