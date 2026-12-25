import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';

/// Empty state: outlined icon box, title, one line of help, optional primary
/// action or any [child].
class BEmptyState extends StatelessWidget {
  const BEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.child,
  });

  final IconData icon;
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final theme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 32,
          vertical: AppSpace.s24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  border: Border.all(color: b.line),
                ),
                child: SizedBox.square(
                  dimension: 56,
                  child: Icon(icon, color: b.fg2, size: 26),
                ),
              ),
              const SizedBox(height: AppSpace.s18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.titleMedium!.copyWith(color: b.fg),
              ),
              const SizedBox(height: AppSpace.s8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.bodyMedium!.copyWith(color: b.fg2),
              ),
              if (child != null) ...[
                const SizedBox(height: AppSpace.s18),
                child!,
              ],
              if (actionLabel != null) ...[
                const SizedBox(height: AppSpace.s18),
                BButton(
                  key: const Key('emptyAction'),
                  label: actionLabel!,
                  onPressed: onAction,
                  expand: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
