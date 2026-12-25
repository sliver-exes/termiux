import 'package:flutter/material.dart';

import 'package:termiux/data/records/sync_record.dart';

IconData recordTypeIcon(RecordType t) => switch (t) {
  RecordType.host => Icons.dns_rounded,
  RecordType.group => Icons.folder_rounded,
  RecordType.identity => Icons.badge_rounded,
  RecordType.sshkey => Icons.key_rounded,
  RecordType.snippet => Icons.code_rounded,
  RecordType.forward => Icons.swap_horiz_rounded,
  RecordType.knownhost => Icons.verified_user_rounded,
  RecordType.setting => Icons.settings_rounded,
  RecordType.unknown => Icons.help_outline_rounded,
};

String recordTypeLabel(RecordType t) => switch (t) {
  RecordType.host => 'Host',
  RecordType.group => 'Group',
  RecordType.identity => 'Identity',
  RecordType.sshkey => 'Key',
  RecordType.snippet => 'Snippet',
  RecordType.forward => 'Port forward',
  RecordType.knownhost => 'Known host',
  RecordType.setting => 'Setting',
  RecordType.unknown => 'Unknown',
};

/// Human name of a record from its data (never shows secrets).
String recordTitle(SyncRecord r) {
  for (final k in const ['label', 'name', 'title', 'address', 'host']) {
    final v = r.data[k];
    if (v is String && v.isNotEmpty) {
      return v;
    }
  }
  return recordTypeLabel(r.type);
}

String shortDevice(String id) => id.length <= 8 ? id : id.substring(0, 8);

String formatDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}
