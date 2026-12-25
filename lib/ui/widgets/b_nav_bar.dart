import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/transitions.dart';

/// One destination of a [BNavBar].
class BNavItem {
  const BNavItem({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.badge,
  });

  final Widget icon;
  final Widget? selectedIcon;
  final String label;

  /// Optional badge widget drawn over the icon.
  final Widget? badge;
}

/// Bottom bar: hairline on top, 78 dp including 18 dp padding, mono 10.5
/// labels and a 2 px accent marker that slides to the selected slot
/// (transform only). Built on [NavigationBar] so semantics and predictive
/// back keep working; the Material indicator is transparent.
class BNavBar extends StatefulWidget {
  const BNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<BNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<BNavBar> createState() => _BNavBarState();
}

class _BNavBarState extends State<BNavBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late Animation<double> _pos;
  CurvedAnimation? _curve;

  @override
  void initState() {
    super.initState();
    // Created here, not lazily: dispose must never create the controller.
    _c = AnimationController(vsync: this, duration: AppMotion.enter);
    _pos = AlwaysStoppedAnimation(widget.selectedIndex.toDouble());
  }

  @override
  void didUpdateWidget(BNavBar old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) {
      final from = _pos.value;
      _c.duration = motionDuration(context);
      _curve?.dispose();
      _curve = CurvedAnimation(parent: _c, curve: AppMotion.curve);
      _pos = Tween<double>(
        begin: from,
        end: widget.selectedIndex.toDouble(),
      ).animate(_curve!);
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curve?.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final n = widget.items.length;
    final inset = MediaQuery.paddingOf(context).bottom;
    final extra = math.max(0.0, AppSize.navBarPad - inset);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.bg,
        border: Border(top: BorderSide(color: b.line)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: extra),
        child: Stack(
          children: [
            NavigationBar(
              height: AppSize.navBar - AppSize.navBarPad,
              selectedIndex: widget.selectedIndex,
              onDestinationSelected: widget.onSelected,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final it in widget.items)
                  NavigationDestination(
                    icon: it.badge == null
                        ? it.icon
                        : Badge(label: it.badge, child: it.icon),
                    selectedIcon: it.selectedIcon ?? it.icon,
                    label: it.label,
                  ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: FractionallySizedBox(
                    widthFactor: 1 / n,
                    alignment: Alignment.centerLeft,
                    child: AnimatedBuilder(
                      animation: _pos,
                      builder: (context, child) => FractionalTranslation(
                        translation: Offset(_pos.value, 0),
                        child: child,
                      ),
                      child: _Marker(accent: b.accent),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 2 px marker at 22% insets with a static 24 px glow below it.
class _Marker extends StatelessWidget {
  const _Marker({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: 0.56,
    child: SizedBox(
      height: 24,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0.22),
              accent.withValues(alpha: 0),
            ],
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 2,
            width: double.infinity,
            child: ColoredBox(color: accent),
          ),
        ),
      ),
    ),
  );
}
