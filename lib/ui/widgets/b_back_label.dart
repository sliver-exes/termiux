import 'package:flutter/material.dart';

/// App bar back control: arrow plus the parent page title (hit area at least
/// 84.6 x 48 dp, arrow 24 dp).
class BBackLabel extends StatelessWidget {
  const BBackLabel(this.label, {super.key});

  final String label;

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
