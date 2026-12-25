import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';

/// The four status tones. Colours come from [TxColors], so light and dark both
/// stay AA and every screen reports status the same way.
enum TxTone { running, stopped, warning, error }

extension TxToneColor on TxTone {
  Color of(TxColors c) => switch (this) {
    TxTone.running => c.success,
    TxTone.stopped => c.statusStopped,
    TxTone.warning => c.warn,
    TxTone.error => c.danger,
  };
}

/// Status chip in the B style: hairline border and a mono label in the tone
/// colour (the text repeats the state, so colour is never the only signal).
class TxStatusChip extends StatelessWidget {
  const TxStatusChip({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final TxTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.tx;
    final color = tone.of(c);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tx.radiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: color),
              const SizedBox(width: Tx.s4),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
