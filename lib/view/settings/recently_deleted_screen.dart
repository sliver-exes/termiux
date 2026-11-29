import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';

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

  @override
  Widget build(BuildContext context) {
    final items = _store.trash();
    final retention = tombstoneRetention.inDays;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const GlassAppBar(title: Text('Recently deleted')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: items.isEmpty
                ? Center(
                    key: const Key('trashEmpty'),
                    child: Text(
                      'Nothing here. Deleted items stay $retention days.',
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final r in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GlassCard(
                            child: ListTile(
                              key: Key('trash_${r.id}'),
                              leading: Icon(recordTypeIcon(r.type)),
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
                                    onPressed: () => _store.restore(r.id),
                                  ),
                                  IconButton(
                                    key: Key('forever_${r.id}'),
                                    tooltip: 'Delete forever',
                                    icon: const Icon(
                                      Icons.delete_forever_rounded,
                                    ),
                                    onPressed: () => _forever(r),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
