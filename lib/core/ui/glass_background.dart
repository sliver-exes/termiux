import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';

/// Legacy name kept for screens that still wrap themselves in it (the lock
/// screen, page transitions). It is now a flat fill in the app background
/// colour: the glass blobs are gone with the Termius-style theme.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: context.glass.bgTop, child: child);
}
