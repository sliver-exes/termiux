import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Light haptic tick for taps on actions.
void lightHaptic() {
  try {
    HapticFeedback.selectionClick();
  } on Object {
    // No haptics on this platform.
  }
}

/// Pushes [page] on the root navigator (above the shell's bars).
Future<T?> pushPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push<T>(MaterialPageRoute<T>(builder: (_) => page));
