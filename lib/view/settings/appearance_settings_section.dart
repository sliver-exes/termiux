import 'package:flutter/material.dart';
import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/settings/app_icon_picker.dart';
import 'package:termiux/view/settings/settings_widgets.dart';

String accentLabel(AppLocalizations l10n, AccentChoice a) => switch (a) {
  AccentChoice.blue => 'Mint',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The accent chips and the reduce-transparency switch listen to the
        // prefs; the display-size slider below keeps its own preview value.
        ListenableBuilder(
          listenable: prefs,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BPanel(
                margin: const EdgeInsets.only(bottom: AppSpace.s12),
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.palette_rounded,
                          size: 20,
                          color: context.b.fg2,
                        ),
                        const SizedBox(width: AppSpace.s12),
                        Text(
                          l10n.accentSetting,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s12),
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s8,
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
              const AppIconPicker(),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    key: const Key('reduceTransparencySwitch'),
                    secondary: Icon(
                      Icons.blur_off_rounded,
                      size: 20,
                      color: context.b.fg2,
                    ),
                    title: Text(l10n.reduceTransparencySetting),
                    subtitle: Text(l10n.reduceTransparencySettingSubtitle),
                    value: prefs.reduceTransparency,
                    onChanged: prefs.setReduceTransparency,
                  ),
                ],
              ),
            ],
          ),
        ),
        const _DisplaySizeRow(),
      ],
    );
  }
}

/// Display size. Dragging only moves a local preview value; the preference
/// (which rescales the whole app) is committed when the drag ends.
class _DisplaySizeRow extends StatefulWidget {
  const _DisplaySizeRow();

  @override
  State<_DisplaySizeRow> createState() => _DisplaySizeRowState();
}

class _DisplaySizeRowState extends State<_DisplaySizeRow> {
  late double _preview = AppPreferences.instance.displayScale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final percent = (_preview * 100).round();
    return SettingsGroup(
      children: [
        ListTile(
          leading: Icon(Icons.zoom_in_rounded, size: 20, color: context.b.fg2),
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
                value: _preview,
                label: l10n.displaySizeValue('$percent'),
                onChanged: (v) {
                  final next = clampDisplayScale(v);
                  if (next != _preview) {
                    setState(() => _preview = next);
                  }
                },
                onChangeEnd: AppPreferences.instance.setDisplayScale,
              ),
            ],
          ),
          trailing: Text(l10n.displaySizeValue('$percent')),
        ),
      ],
    );
  }
}
