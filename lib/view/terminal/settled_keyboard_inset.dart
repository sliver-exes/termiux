import 'dart:async';

import 'package:flutter/widgets.dart';

/// Gives the terminal ONE layout per keyboard open or close, like Termux
/// (adjustResize -> onSizeChanged -> updateSize), instead of one per IME
/// animation frame.
///
/// Flutter reports `viewInsets.bottom` on every frame of the keyboard
/// animation. Sizing the PlatformView from it resized the native view, the
/// emulator (reflow) and the PTY on each frame. Here [builder] gets both:
///  * `raw`: the live inset, for things that must follow the keyboard
///    (the extra-keys bar);
///  * `settled`: the inset to size the terminal with. It jumps once, at the
///    first frame of the animation to the last known keyboard height (or to 0
///    when closing), and otherwise once [settleDelay] after the inset stops
///    changing.
class SettledKeyboardInset extends StatefulWidget {
  const SettledKeyboardInset({
    required this.builder,
    this.settleDelay = const Duration(milliseconds: 120),
    super.key,
  });

  final Widget Function(BuildContext context, double raw, double settled)
  builder;
  final Duration settleDelay;

  /// Last keyboard height seen at rest per orientation, to size the terminal
  /// at the start of the next opening animation. The keyboard is a different
  /// height in portrait and landscape, so one value would be wrong after a
  /// rotation.
  static final Map<Orientation, double> lastOpenInsets = {};

  @override
  State<SettledKeyboardInset> createState() => _SettledKeyboardInsetState();
}

class _SettledKeyboardInsetState extends State<SettledKeyboardInset> {
  double _settled = 0;
  double _prevRaw = 0;
  bool _primed = false;
  Timer? _timer;
  Orientation _orientation = Orientation.portrait;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _settle(double value) {
    _settled = value;
    if (value > 0) {
      SettledKeyboardInset.lastOpenInsets[_orientation] = value;
    }
  }

  void _track(double raw) {
    if (!_primed) {
      _primed = true;
      _prevRaw = raw;
      _settle(raw);
      return;
    }
    if (raw == _settled) {
      _timer?.cancel();
      _prevRaw = raw;
      return;
    }
    // First frame of an animation that starts at rest: take the target now.
    if (_prevRaw == _settled) {
      final known = SettledKeyboardInset.lastOpenInsets[_orientation];
      if (raw > _prevRaw && known != null) {
        _settle(known);
      } else if (raw < _prevRaw) {
        _settle(0);
      }
    }
    _prevRaw = raw;
    _timer?.cancel();
    if (raw != _settled) {
      _timer = Timer(widget.settleDelay, () {
        if (mounted) {
          setState(() => _settle(_prevRaw));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _orientation = MediaQuery.orientationOf(context);
    _track(MediaQuery.viewInsetsOf(context).bottom);
    return widget.builder(context, _prevRaw, _settled);
  }
}
