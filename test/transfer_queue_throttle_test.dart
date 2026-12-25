import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';

void main() {
  test('a dropped progress tick still paints within 100 ms', () async {
    final progress = StreamController<SftpProgress>();
    final queue = TransferQueue();
    final job = queue.add(
      TransferJob(name: 'f', upload: true, run: (_) => progress.stream),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(job.state, JobState.running);

    var notes = 0;
    job.addListener(() => notes++);
    // Inside the 100 ms window after the "running" notification: dropped.
    progress.add(const SftpProgress(50, 100, false));
    await Future<void>.delayed(Duration.zero);
    expect(job.transferred, 50);
    expect(notes, 0, reason: 'the tick is throttled');

    // No further tick arrives; the trailing flush paints the numbers.
    await Future<void>.delayed(const Duration(milliseconds: 160));
    expect(notes, 1);

    // A burst is still throttled to one notification per window.
    for (var i = 1; i <= 20; i++) {
      progress.add(SftpProgress(50 + i, 100, false));
    }
    await Future<void>.delayed(Duration.zero);
    expect(notes, lessThanOrEqualTo(2));
    await Future<void>.delayed(const Duration(milliseconds: 160));
    expect(notes, lessThanOrEqualTo(3));
    expect(job.fraction, closeTo(0.70, 1e-9));

    await progress.close();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(job.state, JobState.done);
    queue.dispose();
    job.dispose();
  });
}
