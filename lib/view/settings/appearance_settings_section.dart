import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/settings/app_icon_picker.dart';

String accentLabel(AppLocalizations l10n, AccentChoice a) => switch (a) {
  AccentChoice.blue => 'Blue',
  AccentChoice.crimson => l10n.accentCrimson,
  AccentChoice.cyan => l10n.accentCyan,
  AccentChoice.purple => l10n.accentPurple,
  AccentChoice.green => l10n.accentGreen,
  AccentChoice.dynamic => l10n.accentDynamic,
};

class AppearanceSettingsSection extends StatelessWidget {
  const AppearanceSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs = AppPreferences.instance;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final percent = (prefs.displayScale * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TxCard(
              margin: const EdgeInsets.only(bottom: Tx.s12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const TxLeading(Icons.palette_rounded),
                        const SizedBox(width: 16),
                        Text(
                          l10n.accentSetting,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in AccentChoice.values)
                          ChoiceChip(
                            key: Key('accent_${a.name}'),
                            avatar: CircleAvatar(
                              backgroundColor: a == AccentChoice.dynamic
                                  ? Theme.of(context).colorScheme.tertiary
                                  : a.color,
                              radius: 8,
                            ),
                            label: Text(accentLabel(l10n, a)),
                            selected: prefs.accent == a,
                            onSelected: (_) {
                              lightHaptic();
                              prefs.setAccent(a);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const AppIconPicker(),
            TxListGroup(
              children: [
                SwitchListTile(
                  key: const Key('reduceTransparencySwitch'),
                  secondary: const TxLeading(Icons.blur_off_rounded),
                  title: Text(l10n.reduceTransparencySetting),
                  subtitle: Text(l10n.reduceTransparencySettingSubtitle),
                  value: prefs.reduceTransparency,
                  onChanged: prefs.setReduceTransparency,
                ),
                ListTile(
                  leading: const TxLeading(Icons.zoom_in_rounded),
                  title: Text(l10n.displaySizeSetting),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.displaySizeSubtitle),
                      Slider(
                        key: const Key('displaySizeSlider'),
                        min: displayScaleMin,
                        max: displayScaleMax,
                        divisions: 9,
                        value: prefs.displayScale,
                        label: l10n.displaySizeValue('$percent'),
                        onChanged: prefs.setDisplayScale,
                      ),
                    ],
                  ),
                  trailing: Text(l10n.displaySizeValue('$percent')),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
