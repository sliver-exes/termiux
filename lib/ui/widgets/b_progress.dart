import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:termiux/ui/b_theme_extensions.dart';

/// Thin progress bar: a track and a fill that is transform-scaled, so a
/// progress update repaints without relayout. Give a fixed [value] or a
/// [listenable] that the bar alone listens to. [BProgress.indeterminate] is for
/// work whose total is unknown: a segment sweeps the track, driven by one
/// animation shared by every indeterminate bar on screen.
class BProgress extends StatelessWidget {
  const BProgress({
    super.key,
    this.value = 0,
    this.listenable,
    this.height = 3,
    this.label = 'Progress',
  }) : indeterminate = false;

  const BProgress.indeterminate({
    super.key,
    this.height = 3,
    this.label = 'Progress',
  }) : value = 0,
       listenable = null,
       indeterminate = true;

  final double value;
  final ValueListenable<double>? listenable;
  final double height;
  final bool indeterminate;

  /// What the bar measures, as a screen reader announces it.
  final String label;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    if (indeterminate) {
      return Semantics(
        label: label,
        value: 'In progress',
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            // The segment travels past both ends of the track; clip it to the
            // bar so it never paints over the neighbouring content.
            child: ClipRect(
              child: ColoredBox(
                color: b.p.track,
                child: _Sweep(
                  color: b.accentFill,
                  still: MediaQuery.disableAnimationsOf(context),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final l = listenable;
    Widget bar(double v) => Semantics(
      label: label,
      value: '${(v.clamp(0.0, 1.0) * 100).round()}%',
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          child: ColoredBox(
            color: b.p.track,
            child: _Fill(value: v, color: b.accentFill),
          ),
        ),
      ),
    );
    return l == null
        ? bar(value)
        : ValueListenableBuilder<double>(
            valueListenable: l,
            builder: (_, v, _) => bar(v),
          );
  }
}

class _Fill extends StatelessWidget {
  const _Fill({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.centerLeft,
    transform: Matrix4.diagonal3Values(value.clamp(0.0, 1.0), 1, 1),
    child: SizedBox.expand(child: ColoredBox(color: color)),
  );
}

/// One ticker for all indeterminate bars: it runs while at least one bar
/// listens and stops when the last one goes away.
class _SweepClock extends ChangeNotifier implements TickerProvider {
  _SweepClock._();

  static final instance = _SweepClock._();
  static const _period = Duration(milliseconds: 1400);

  Ticker? _ticker;
  double _phase = 0;

  /// 0..1, repeating.
  double get phase => _phase;

  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _ticker ??= createTicker((elapsed) {
      _phase =
          (elapsed.inMicroseconds % _period.inMicroseconds) /
          _period.inMicroseconds;
      notifyListeners();
    })..start();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _ticker?.dispose();
      _ticker = null;
    }
  }
}

class _Sweep extends StatelessWidget {
  const _Sweep({required this.color, required this.still});

  final Color color;
  final bool still;

  static const _segment = 0.35;

  @override
  Widget build(BuildContext context) {
    final bar = FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: _segment,
      child: ColoredBox(color: color),
    );
    if (still) {
      // Reduced motion: a static segment, no animation.
      return bar;
    }
    if (!TickerMode.valuesOf(context).enabled) {
      // Covered route or off-stage tab: do not listen to the shared clock,
      // so its ticker is not kept alive for a bar nobody can see.
      return bar;
    }
    return AnimatedBuilder(
      animation: _SweepClock.instance,
      child: bar,
      builder: (_, child) {
        // Travel from fully left of the track to fully right of it.
        final x = -1 + _SweepClock.instance.phase * (1 / _segment + 1);
        return FractionalTranslation(translation: Offset(x, 0), child: child);
      },
    );
  }
}
