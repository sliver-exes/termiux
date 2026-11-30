import 'package:flutter/material.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/view/sftp/transfer_queue.dart';

class SftpQueuePanel extends StatelessWidget {
  const SftpQueuePanel({super.key, 
    required this.queue,
    required this.open,
    required this.onToggle,
  });
  final TransferQueue queue;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    if (queue.jobs.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final active = queue.jobs.where((j) => j.active).length;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('queueHeader'),
              dense: true,
              leading: const TxLeading(Icons.swap_vert_rounded),
              title: Text(
                active > 0
                    ? '$active transfer${active == 1 ? '' : 's'} running'
                    : 'Transfers finished',
              ),
              trailing: Icon(open ? Icons.expand_more_rounded : Icons.expand_less_rounded),
              onTap: onToggle,
            ),
            if (open)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final j in queue.jobs)
                      ListenableBuilder(
                        listenable: j,
                        builder: (_, _) => ListTile(
                          key: Key('job_${j.name}'),
                          dense: true,
                          leading: TxLeading(
                            j.upload ? Icons.upload_rounded : Icons.download_rounded,
                          ),
                          title: Text(j.name),
                          subtitle: j.state == JobState.running
                              ? LinearProgressIndicator(value: j.fraction)
                              : Text(
                                  j.error ?? j.state.name,
                                  style: TextStyle(
                                    color: j.state == JobState.failed
                                        ? scheme.error
                                        : null,
                                  ),
                                ),
                          trailing: j.active
                              ? IconButton(
                                  key: Key('jobCancel_${j.name}'),
                                  tooltip: 'Cancel',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => queue.cancel(j),
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
