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

/// The app's one page transition: fade-through, 280 ms, emphasized easing.
/// The outgoing page fades out over the first part, the incoming page fades
/// in with a small scale-up. Used for every route and platform.
class TxFadeThroughBuilder extends PageTransitionsBuilder {
  const TxFadeThroughBuilder();

  static const duration = Duration(milliseconds: 280);

  @override
  Duration get transitionDuration => duration;

  @override
  Duration get reverseTransitionDuration => duration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // "Remove animations": show the page at once.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final inCurve = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.3, 1, curve: Easing.emphasizedDecelerate),
      reverseCurve: Curves.linear,
    );
    final outCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.3, curve: Easing.emphasizedAccelerate),
    );
    return FadeTransition(
      opacity: ReverseAnimation(outCurve),
      child: FadeTransition(
        opacity: inCurve,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(inCurve),
          child: child,
        ),
      ),
    );
  }
}

/// Duration for a state-change animation: [ms] normally, zero when the
/// system "Remove animations" setting is on.
Duration txDuration(BuildContext context, [int ms = 200]) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
    ? Duration.zero
    : Duration(milliseconds: ms);
