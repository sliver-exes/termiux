import 'package:flutter/material.dart';

import 'package:termiux/ui/tokens.dart';

/// B page transition: the incoming page fades in over 150 ms while nudging up
/// 6 px; the outgoing page fades out over 90 ms. Only opacity and a transform
/// animate, and the curved animations are created once per route.
class BPageTransitionsBuilder extends PageTransitionsBuilder {
  const BPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.enter;

  @override
  Duration get reverseTransitionDuration => AppMotion.exit;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // "Remove animations": show the page at once.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return child;
    }
    return _BTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class _BTransition extends StatefulWidget {
  const _BTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_BTransition> createState() => _BTransitionState();
}

class _BTransitionState extends State<_BTransition> {
  late CurvedAnimation _in;
  late CurvedAnimation _out;

  void _bind() {
    _in = CurvedAnimation(
      parent: widget.animation,
      curve: AppMotion.curve,
      reverseCurve: Curves.linear,
    );
    _out = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: Curves.linear,
    );
  }

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(_BTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation ||
        old.secondaryAnimation != widget.secondaryAnimation) {
      _in.dispose();
      _out.dispose();
      _bind();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: ReverseAnimation(_out),
    child: FadeTransition(
      opacity: _in,
      child: AnimatedBuilder(
        animation: _in,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, AppMotion.nudge * (1 - _in.value)),
          child: child,
        ),
      ),
    ),
  );
}

/// Duration for a state-change animation: [ms] normally, zero when the
/// system "Remove animations" setting is on.
Duration motionDuration(BuildContext context, [int ms = 150]) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// The theme's page transitions: Android keeps the framework predictive-back
/// builder, every other platform uses [BPageTransitionsBuilder].
const bPageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    TargetPlatform.iOS: BPageTransitionsBuilder(),
    TargetPlatform.linux: BPageTransitionsBuilder(),
    TargetPlatform.macOS: BPageTransitionsBuilder(),
    TargetPlatform.windows: BPageTransitionsBuilder(),
  },
);
