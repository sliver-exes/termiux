import 'package:flutter/services.dart';

/// Light haptic tick for taps on actions.
void lightHaptic() {
  try {
    HapticFeedback.selectionClick();
  } on Object {
    // No haptics on this platform.
  }
}
