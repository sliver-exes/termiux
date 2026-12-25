import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Tab strip: 36 dp painted tabs (48 dp tall hit area), mono 12, a 2 px accent
/// underline on the selected one and a hairline under the strip. Scrolls
/// sideways when it overflows and keeps the selected tab in view.
class BTabBar extends StatefulWidget {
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
  State<BTabBar> createState() => _BTabBarState();
}

class _BTabBarState extends State<BTabBar> {
  final _keys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(BTabBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index || old.labels.length != widget.labels.length) {
      _reveal();
    }
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.index < 0 || widget.index >= _keys.length) {
        return;
      }
      final ctx = _keys[widget.index].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    while (_keys.length < widget.labels.length) {
      _keys.add(GlobalKey());
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: SizedBox(
        height: AppSize.hit,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: Row(
            children: [
              for (var i = 0; i < widget.labels.length; i++)
                _tab(b, i, i == widget.index),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BColors b, int i, bool on) {
    return Semantics(
      key: _keys[i],
      button: true,
      selected: on,
      child: InkWell(
        onTap: () => widget.onChanged(i),
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppSize.hit,
            minHeight: AppSize.hit,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: AppSize.tab,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: on ? b.accent : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s12,
                  ),
                  child: Center(
                    child: Text(
                      widget.labels[i],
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
        ),
      ),
    );
  }
}
