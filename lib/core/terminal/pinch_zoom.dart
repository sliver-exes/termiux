import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Detects a two-finger pinch without joining the gesture arena, so scrolling,
/// taps and selection inside [child] keep working. Reports the scale relative
/// to the moment the second finger touched down.
class PinchZoomDetector extends StatefulWidget {
  const PinchZoomDetector({
    super.key,
    required this.child,
    required this.onStart,
    required this.onScale,
    required this.onEnd,
  });

  final Widget child;
  final VoidCallback onStart;
  final ValueChanged<double> onScale;
  final VoidCallback onEnd;

  @override
  State<PinchZoomDetector> createState() => _PinchZoomDetectorState();
}

class _PinchZoomDetectorState extends State<PinchZoomDetector> {
  final Map<int, Offset> _pointers = {};
  double? _startDistance;

  double get _distance {
    final points = _pointers.values.take(2).toList();
    return (points[0] - points[1]).distance;
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2 && _startDistance == null) {
      final d = _distance;
      if (d > 0) {
        _startDistance = d;
        widget.onStart();
      }
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) {
      return;
    }
    _pointers[e.pointer] = e.position;
    final start = _startDistance;
    if (start != null && _pointers.length >= 2) {
      widget.onScale(math.max(0.1, _distance / start));
    }
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_startDistance != null && _pointers.length < 2) {
      _startDistance = null;
      widget.onEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: widget.child,
    );
  }
}
