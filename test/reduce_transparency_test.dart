import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/core/ui/termius_theme.dart';

void main() {
  test('the theme carries the Reduce transparency setting', () {
    bool reduced(bool value) => buildTermiusTheme(
      brightness: Brightness.dark,
      reduceTransparency: value,
    ).extension<GlassTokens>()!.reduceTransparency;

    expect(reduced(true), isTrue);
    expect(reduced(false), isFalse);
  });
}
