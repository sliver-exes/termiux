import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';

/// Bottom strip of the file browser: a header with the running count and,
/// when open, one fixed-height row per job. Each row listens to its own job,
/// so a progress tick repaints that row's bar only.
class SftpQueuePanel extends StatelessWidget {
  const SftpQueuePanel({
    super.key,
    required this.queue,
    required this.open,
    required this.onToggle,
  });
  final TransferQueue queue;
  final bool open;
  final VoidCallback onToggle;

  static const _rowHeight = 68.0;
  static const _maxHeight = 224.0;

  @override
  Widget build(BuildContext context) {
    final jobs = queue.jobs;
    if (jobs.isEmpty) return const SizedBox.shrink();
    final b = context.b;
    final text = Theme.of(context).textTheme;
    final active = jobs.where((j) => j.active).length;
    // Grows with the text scale so a name plus an error line never overflows.
    final rowHeight = MediaQuery.textScalerOf(context).scale(_rowHeight);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.surf,
        border: Border(top: BorderSide(color: b.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              key: const Key('queueHeader'),
              onTap: onToggle,
              splashFactory: NoSplash.splashFactory,
              highlightColor: b.surf2,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSize.hit),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.screen,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.swap_vert_rounded, size: 20, color: b.fg2),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                        child: Text(
                          active > 0
                              ? '$active transfer${active == 1 ? '' : 's'} running'
                              : 'Transfers finished',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium!.copyWith(
                            color: b.fg,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (jobs.any((j) => !j.active))
                        TextButton(
                          key: const Key('queueClear'),
                          onPressed: queue.clearFinished,
                          child: const Text('Clear'),
                        ),
                      Icon(
                        open
                            ? Icons.expand_more_rounded
                            : Icons.expand_less_rounded,
                        color: b.fg2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (open)
              SizedBox(
                height: math.min(_maxHeight, jobs.length * rowHeight),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemExtent: rowHeight,
                  itemCount: jobs.length,
                  itemBuilder: (_, i) => _JobRow(job: jobs[i], queue: queue),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.job, required this.queue});

  final TransferJob job;
  final TransferQueue queue;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: job,
      builder: (_, _) {
        final failed = job.state == JobState.failed;
        return DecoratedBox(
          key: Key('job_${job.name}'),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: b.line)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: AppSpace.screen, right: 6),
            child: Row(
              children: [
                Icon(
                  job.upload
                      ? Icons.upload_rounded
                      : Icons.download_rounded,
                  size: 20,
                  color: b.fg2,
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium!.copyWith(
                          color: b.fg,
                          fontFamily: AppFont.mono,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (job.state == JobState.running)
                        job.fraction == null
                            ? const BProgress.indeterminate()
                            : BProgress(value: job.fraction!)
                      else
                        Text(
                          job.error ?? _label(job.state),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall!.copyWith(
                            color: failed ? b.p.bad : b.fg3Text,
                          ),
                        ),
                    ],
                  ),
                ),
                if (job.active)
                  IconButton(
                    key: Key('jobCancel_${job.name}'),
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => queue.cancel(job),
                  )
                else
                  IconButton(
                    key: Key('jobDismiss_${job.name}'),
                    tooltip: 'Dismiss',
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () => queue.dismiss(job),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _label(JobState s) => switch (s) {
  JobState.queued => 'Queued',
  JobState.running => 'Running',
  JobState.done => 'Done',
  JobState.failed => 'Failed',
  JobState.cancelled => 'Cancelled',
};
