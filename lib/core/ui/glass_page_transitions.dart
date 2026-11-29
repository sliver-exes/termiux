import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_background.dart';

/// Page transition: fade plus a small upward slide. Every page brings its own
/// opaque [GlassBackground], so two overlapping pages never show through each
/// other and the static background is painted once per page.
class GlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassPageTransitionsBuilder();

  static final _slide = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Dialog-like routes keep their own barrier and are not wrapped.
    if (route.fullscreenDialog || route.opaque == false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: SlideTransition(
        position: animation.drive(_slide),
        child: GlassBackground(child: child),
      ),
    );
  }
}
