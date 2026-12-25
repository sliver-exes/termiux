import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Keyboard-key chip: 1 px border, radius 5, mono 11.
class BKbd extends StatelessWidget {
  const BKbd(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: b.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppFont.mono,
            fontSize: 11,
            height: 14 / 11,
            fontWeight: FontWeight.w500,
            color: b.fg2,
          ),
        ),
      ),
    );
  }
}
