import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Section title of the settings list ("Account", "Terminal").
class SettingsHeader extends StatelessWidget {
  const SettingsHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 7.9),
    child: SizedBox(
      height: 22.9,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}

/// Full-width hairline between two settings sections, with the section gap.
class SettingsSectionBreak extends StatelessWidget {
  const SettingsSectionBreak({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 23),
    child: Divider(height: 1, thickness: 1, color: Tx.lightGrey4),
  );
}

/// One flat settings row: title (16 sp), optional summary (14 sp) and a
/// trailing widget (chevron or switch). A one-line row is 50.3 dp high and a
/// title plus summary row 65.9 dp, as in Termius.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.summary,
    this.trailing,
    this.onTap,
    this.minHeight = 0,
    this.chevron = false,
  });

  final String title;
  final String? summary;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double minHeight;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (summary != null && summary!.isNotEmpty)
                      Text(
                        summary!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: tx.muted,
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
              if (chevron)
                // The 24 dp chevron must not make a one-line row taller.
                SizedBox(
                  width: 24,
                  height: 18.3,
                  child: OverflowBox(
                    maxHeight: 24,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: tx.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings row with a switch on the right.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.title,
    this.summary,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? summary;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SettingsRow(
    title: title,
    summary: summary,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    trailing: SizedBox(
      // The switch is 32 dp high; keep the row at the text height.
      width: 52,
      height: 18.3,
      child: OverflowBox(
        maxHeight: 32,
        child: Switch(value: value, onChanged: onChanged),
      ),
    ),
  );
}

/// A drill-down page of the settings list: back label, title and content.
class SettingsSubPage extends StatelessWidget {
  const SettingsSubPage({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: 88.8,
      leading: const TxBackLabel('Settings'),
      title: Text(title),
    ),
    body: PageFrame(
      maxWidth: 640,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        children: [child],
      ),
    ),
  );
}
