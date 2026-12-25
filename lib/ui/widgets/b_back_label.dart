import 'package:flutter/material.dart';

/// App bar back control: arrow plus the parent page title (hit area at least
/// 84.6 x 48 dp, arrow 24 dp).
class BBackLabel extends StatelessWidget {
  const BBackLabel(this.label, {super.key});

  final String label;

  /// Width for the app bar's `leadingWidth`: the arrow, the paddings and the
  /// label at the current text scale, never under the 84.6 dp minimum nor over
  /// half the screen.
  static double leadingWidth(BuildContext context, String label) {
    const chrome = 4.2 + 12.2 + 24 + 4.9 + 8;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = chrome + painter.width.ceilToDouble() + 4;
    painter.dispose();
    final cap = MediaQuery.sizeOf(context).width * 0.5;
    return w.clamp(84.6 + 4.2, cap < 88.8 ? 88.8 : cap);
  }

  @override
  Widget build(BuildContext context) {
    final back = MaterialLocalizations.of(context).backButtonTooltip;
    return Padding(
      padding: const EdgeInsets.only(left: 4.2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: back,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            label: '$back, $label',
            excludeSemantics: true,
            child: InkWell(
              key: const Key('backLabel'),
              borderRadius: BorderRadius.circular(24),
              onTap: () => Navigator.maybePop(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 84.6,
                  minHeight: 48,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12.2, right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.arrow_back_rounded, size: 24),
                      const SizedBox(width: 4.9),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w400),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
