import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// A titled group of settings rows: mono section header over a hairline, then
/// flat rows that each carry their own hairline. No card, no clip.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title != null) BSectionHeader(title!.toUpperCase()),
      // ListTile rows share the SettingsRow inset (the theme default is the
      // 18 dp screen padding, which the page already applies).
      ListTileTheme(
        data: const ListTileThemeData(
          contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.s4),
        ),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              children[i],
            ],
          ],
        ),
      ),
      const Divider(height: 1),
      const SizedBox(height: AppSpace.s12),
    ],
  );
}

/// One settings row: 20 dp leading icon, title, optional summary (wraps) and
/// a trailing widget (chevron or switch). Painted about 40 dp, hit area at
/// least 48 dp, hairline underneath, a press flashes surf2.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.icon,
    this.summary,
    this.trailing,
    this.onTap,
    this.minHeight = AppSize.hit,
    this.chevron = false,
  });

  final IconData? icon;
  final String title;
  final String? summary;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double minHeight;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    final sub = summary;
    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      highlightColor: b.surf2,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpace.rowV,
            horizontal: AppSpace.s4,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: b.fg2),
                const SizedBox(width: AppSpace.s12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: text.titleMedium!.copyWith(color: b.fg)),
                    if (sub != null && sub.isNotEmpty)
                      Text(
                        sub,
                        style: text.bodyMedium!.copyWith(
                          color: b.fg3Text,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
              if (chevron)
                Icon(Icons.chevron_right_rounded, size: 20, color: b.fg3Text),
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings row with a switch on the right (styled by the theme).
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.title,
    this.icon,
    this.summary,
    required this.value,
    required this.onChanged,
  });

  final IconData? icon;
  final String title;
  final String? summary;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SettingsRow(
      title: title,
      icon: icon,
      summary: summary,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: Padding(
        padding: const EdgeInsets.only(left: AppSpace.s8),
        child: Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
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
      leadingWidth: BBackLabel.leadingWidth(context, 'Settings'),
      leading: const BBackLabel('Settings'),
      title: Text(title),
    ),
    body: PageFrame(
      maxWidth: 640,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.screen,
          0,
          AppSpace.screen,
          16,
        ),
        children: [child],
      ),
    ),
  );
}
