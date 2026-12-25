import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Deleted items that still hold their data. Deleted items stay here for 90
/// days; Restore writes a new version that wins on every device, Delete
/// forever clears the data (and syncs that).
class RecentlyDeletedScreen extends StatefulWidget {
  const RecentlyDeletedScreen({super.key, this.store});
  final RecordStore? store;

  @override
  State<RecentlyDeletedScreen> createState() => _RecentlyDeletedScreenState();
}

class _RecentlyDeletedScreenState extends State<RecentlyDeletedScreen> {
  late final RecordStore _store = widget.store ?? Services.instance.store;
  StreamSubscription<RecordChange>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _store.changes().listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _forever(SyncRecord r) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete forever?',
      message:
          '"${recordTitle(r)}" will be erased on all your devices. This '
          'cannot be undone.',
      confirmLabel: 'Delete forever',
    );
    if (ok) await _store.purgeForever(r.id);
  }

  Future<void> _restore(SyncRecord r) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _store.restore(r.id);
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not restore the item')),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text('Restored "${recordTitle(r)}"')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _store.trash();
    final retention = tombstoneRetention.inDays;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: BBackLabel.leadingWidth(context, 'Backup & sync'),
        leading: const BBackLabel('Backup & sync'),
        title: const Text('Recently deleted'),
      ),
      body: SafeArea(
        child: PageFrame(
          maxWidth: 640,
          child: items.isEmpty
              ? BEmptyState(
                  key: const Key('trashEmpty'),
                  icon: Icons.delete_outline_rounded,
                  title: 'Nothing here',
                  text: 'Deleted items stay $retention days.',
                )
              : ListView(
                  padding: const EdgeInsets.all(AppSpace.screen),
                  children: [
                    for (final r in items)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: context.b.line),
                          ),
                        ),
                        child: ListTile(
                          key: Key('trash_${r.id}'),
                          leading: BLeadingIcon(recordTypeIcon(r.type)),
                          title: Text(recordTitle(r)),
                          subtitle: Text(
                            'Deleted ${formatDateTime(DateTime.fromMillisecondsSinceEpoch(r.updatedAt))}'
                            ' by ${r.deviceId == _store.deviceId ? 'this device' : 'device ${shortDevice(r.deviceId)}'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                key: Key('restore_${r.id}'),
                                tooltip: 'Restore',
                                icon: const Icon(Icons.restore_rounded),
                                onPressed: () => _restore(r),
                              ),
                              IconButton(
                                key: Key('forever_${r.id}'),
                                tooltip: 'Delete forever',
                                icon: const Icon(Icons.delete_forever_rounded),
                                onPressed: () => _forever(r),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
