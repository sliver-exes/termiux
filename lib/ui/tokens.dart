import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart' show immutable;

/// Design direction B ("bold minimal"): flat near-black surfaces, hairline
/// dividers, one accent that only marks the active state.
///
/// This file is the same in Termiux and PVE Manager except [AppAccent].

/// The app accent. Termiux uses a mint green.
abstract final class AppAccent {
  static const color = Color(0xff3ddc97);
  static const ink = Color(0xff04140c);
  static const soft = Color(0x243ddc97);
  static const chart1 = Color(0xff2ab878);
  static const chart2 = Color(0xff7f93f5);
}

/// Neutral and status colours of one brightness.
@immutable
class BPalette {
  const BPalette({
    required this.bg,
    required this.surf,
    required this.surf2,
    required this.line,
    required this.fg,
    required this.fg2,
    required this.fg3,
    required this.fg3Text,
    required this.ok,
    required this.warn,
    required this.bad,
    required this.track,
  });

  final Color bg;
  final Color surf;
  final Color surf2;
  final Color line;
  final Color fg;
  final Color fg2;

  /// Hint and decorative colour only (3:1); small text uses [fg3Text].
  final Color fg3;
  final Color fg3Text;
  final Color ok;
  final Color warn;
  final Color bad;
  final Color track;

  static const dark = BPalette(
    bg: Color(0xff0a0a0b),
    surf: Color(0xff111113),
    surf2: Color(0xff1a1a1d),
    line: Color(0xff232327),
    fg: Color(0xffececee),
    fg2: Color(0xffa0a0a9),
    fg3: Color(0xff6a6a73),
    fg3Text: Color(0xff85858f),
    ok: Color(0xff46c28a),
    warn: Color(0xffe5b33a),
    bad: Color(0xfff0615d),
    track: Color(0xff26262a),
  );

  /// The B inverse: same structure on a light ground.
  static const light = BPalette(
    bg: Color(0xfff6f6f7),
    surf: Color(0xffffffff),
    surf2: Color(0xffeeeef0),
    line: Color(0xffe0e0e5),
    fg: Color(0xff111113),
    fg2: Color(0xff4f4f58),
    fg3: Color(0xff7a7a84),
    fg3Text: Color(0xff62626c),
    ok: Color(0xff12794a),
    warn: Color(0xff8a5d00),
    bad: Color(0xffc4272b),
    track: Color(0xffdcdce1),
  );
}

/// Spacing scale (dp). Screen padding is [screen]; rows have no gap.
abstract final class AppSpace {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s18 = 18.0;
  static const s24 = 24.0;
  static const screen = 18.0;
  static const rowV = 12.0;
}

/// Corner radii (dp). Rows are square: they are separated by hairlines.
abstract final class AppRadius {
  static const panel = 8.0;
  static const row = 0.0;
  static const chip = 5.0;
  static const key = 6.0;
  static const button = 8.0;
  static const input = 8.0;
  static const sheet = 12.0;
  static const fab = 12.0;
}

/// Sizes of the chrome (dp).
abstract final class AppSize {
  static const navBar = 78.0;
  static const navBarPad = 18.0;
  static const tab = 36.0;
  static const button = 38.0;
  static const input = 40.0;
  static const fab = 52.0;
  static const hit = 48.0;
  static const rowIcon = 30.0;
}

/// Motion: 150 ms enter, 90 ms exit.
abstract final class AppMotion {
  static const enter = Duration(milliseconds: 150);
  static const exit = Duration(milliseconds: 90);
  static const curve = Cubic(0.2, 0, 0, 1);
  static const nudge = 6.0;
}

/// Font families. Mono is for hosts, paths, ids, nav and tab labels.
abstract final class AppFont {
  static const sans = 'Inter';
  static const mono = 'JetBrainsMono';
}
