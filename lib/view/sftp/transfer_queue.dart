import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';

enum JobState { queued, running, done, failed, cancelled }

class TransferJob extends ChangeNotifier {
  TransferJob({required this.name, required this.upload, required this.run});

  final String name;
  final bool upload;
  final Stream<SftpProgress> Function(TransferCancel cancel) run;
  final TransferCancel cancel = TransferCancel();
  JobState state = JobState.queued;
  int transferred = 0;
  int total = 0;
  String? error;

  double? get fraction => total <= 0 ? null : (transferred / total).clamp(0, 1);
  bool get active => state == JobState.queued || state == JobState.running;

  void _update(void Function() f) {
    f();
    notifyListeners();
  }
}

/// Runs transfers one after another and reports progress.
class TransferQueue extends ChangeNotifier {
  TransferQueue({this.onJobDone});

  /// Called after a job finished successfully (refresh the listing).
  final void Function(TransferJob job)? onJobDone;
  final List<TransferJob> jobs = [];
  bool _running = false;

  /// Finished jobs kept in the list; older ones are dropped when a job is added.
  static const _maxFinished = 50;

  TransferJob add(TransferJob job) {
    _pruneFinished();
    jobs.add(job);
    job.addListener(notifyListeners);
    notifyListeners();
    unawaited(_pump());
    return job;
  }

  void cancel(TransferJob job) {
    job.cancel.cancel();
    if (job.state == JobState.queued) {
      job._update(() => job.state = JobState.cancelled);
    }
  }

  void _pruneFinished() {
    var finished = jobs.where((j) => !j.active).length;
    jobs.removeWhere((j) {
      if (j.active || finished <= _maxFinished) return false;
      finished--;
      j.removeListener(notifyListeners);
      return true;
    });
  }

  void clearFinished() {
    jobs.removeWhere((j) => !j.active);
    notifyListeners();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        final next = jobs.where((j) => j.state == JobState.queued).firstOrNull;
        if (next == null) break;
        next._update(() => next.state = JobState.running);
        try {
          await for (final pr in next.run(next.cancel)) {
            next._update(() {
              next.transferred = pr.transferred;
              next.total = pr.total;
            });
          }
          if (next.cancel.isCancelled) {
            next._update(() => next.state = JobState.cancelled);
          } else {
            next._update(() => next.state = JobState.done);
            try {
              onJobDone?.call(next);
            } on Object {
              // A failing refresh must not turn a finished transfer into a failed one.
            }
          }
        } on Object catch (e) {
          next._update(() {
            if (next.cancel.isCancelled) {
              next.state = JobState.cancelled;
            } else {
              next.state = JobState.failed;
              next.error = '$e';
            }
          });
        }
      }
    } finally {
      _running = false;
    }
  }
}
