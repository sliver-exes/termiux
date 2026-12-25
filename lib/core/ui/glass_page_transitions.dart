import 'package:flutter/material.dart';

import 'package:termiux/ui/transitions.dart';

export 'package:termiux/ui/transitions.dart' show BPageTransitionsBuilder;

/// Compatibility names for the B page transition (lib/ui/transitions.dart):
/// fade 150 ms plus a 6 px nudge, exit 90 ms. Pages draw their own opaque
/// background, so nothing is wrapped here.
class GlassPageTransitionsBuilder extends BPageTransitionsBuilder {
  const GlassPageTransitionsBuilder();
}

/// The app's page transition on every non-Android platform.
class TxFadeThroughBuilder extends BPageTransitionsBuilder {
  const TxFadeThroughBuilder();

  static const duration = Duration(milliseconds: 150);
}

/// Duration for a state-change animation: [ms] normally, zero when the
/// system "Remove animations" setting is on.
Duration txDuration(BuildContext context, [int ms = 200]) =>
    motionDuration(context, ms);
