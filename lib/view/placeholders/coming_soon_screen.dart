import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';

/// Stand-in for a tab a later phase fills in.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.text,
  });

  final String title;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(title)),
      body: Center(
        child: GlassCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              const Text('Coming soon', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
