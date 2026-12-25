import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Tab strip: 36 dp tabs, mono 12, a 2 px accent underline on the selected
/// one and a hairline under the strip. Scrolls sideways when it overflows.
class BTabBar extends StatelessWidget {
  const BTabBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.padding = const EdgeInsets.only(left: AppSpace.screen),
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: SizedBox(
        height: AppSize.tab,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: padding,
          itemCount: labels.length,
          itemBuilder: (context, i) {
            final on = i == index;
            return Semantics(
              button: true,
              selected: on,
              child: InkWell(
                onTap: () => onChanged(i),
                splashFactory: NoSplash.splashFactory,
                highlightColor: b.surf2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: on ? b.accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: AppSize.hit),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s12,
                      ),
                      child: Center(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: AppFont.mono,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: on ? b.fg : b.fg2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
