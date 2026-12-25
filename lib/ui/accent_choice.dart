import 'package:flutter/material.dart';

/// Accent colour choices. [dynamic] uses Material You when the device has it.
enum AccentChoice {
  blue(Color(0xff2091f6)),
  crimson(Color(0xffdc143c)),
  cyan(Color(0xff22d3ee)),
  purple(Color(0xff9b6bff)),
  green(Color(0xff3ddc97)),
  dynamic(Color(0xff3ddc97));

  const AccentChoice(this.color);

  final Color color;

  static const defaultChoice = AccentChoice.green;

  static AccentChoice fromName(String? name) {
    for (final a in values) {
      if (a.name == name) {
        return a;
      }
    }
    return defaultChoice;
  }
}
