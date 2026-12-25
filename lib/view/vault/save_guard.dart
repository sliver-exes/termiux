import 'dart:io';

import 'package:flutter/material.dart';

/// Shared Save handling for the vault editors: one save at a time, and a
/// failed write is shown instead of escaping as an unhandled error.
mixin SaveGuard<T extends StatefulWidget> on State<T> {
  bool saving = false;

  /// Runs [save] unless one is already running. The editor stays open when it
  /// throws.
  Future<void> guardedSave(Future<void> Function() save) async {
    if (saving) {
      return;
    }
    setState(() => saving = true);
    try {
      await save();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(saveErrorMessage(e))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }
}

/// A sentence for a failed save.
String saveErrorMessage(Object e) {
  if (e is FileSystemException) {
    final text = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    if (e.osError?.errorCode == 28 || text.contains('no space')) {
      return 'Could not save: not enough free space.';
    }
  }
  return 'Could not save: storage error.';
}
