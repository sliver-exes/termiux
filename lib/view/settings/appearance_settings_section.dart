import 'package:flutter/material.dart';
import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/ui/accent_choice.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/helpers.dart';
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
        BPanel(
          margin: const EdgeInsets.only(bottom: AppSpace.s12),
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.palette_rounded, size: 20, color: context.b.fg2),
                  const SizedBox(width: AppSpace.s12),
                  Text(
                    l10n.accentSetting,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              // Only the chips listen to the prefs.
              ListenableBuilder(
                listenable: prefs,
                builder: (context, _) => Wrap(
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
              ),
            ],
          ),
        ),
        const AppIconPicker(),
        const _DisplaySizeRow(),
      ],
    );
  }
}

/// Display size. While dragging, the value goes to
/// [AppPreferences.previewDisplayScale] so the whole app previews it live
/// (nothing is written); the preference is committed when the drag ends.
class _DisplaySizeRow extends StatefulWidget {
  const _DisplaySizeRow();

  @override
  State<_DisplaySizeRow> createState() => _DisplaySizeRowState();
}

class _DisplaySizeRowState extends State<_DisplaySizeRow> {
  late double _preview = AppPreferences.instance.displayScale;
  var _dragging = false;

  @override
  void initState() {
    super.initState();
    AppPreferences.instance.addListener(_resync);
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_resync);
    AppPreferences.instance.previewDisplayScale.value = null;
    super.dispose();
  }

  /// A restored backup or reload can change the committed value while the
  /// page is open; follow it unless the person is dragging.
  void _resync() {
    final committed = AppPreferences.instance.displayScale;
    if (!_dragging && committed != _preview) {
      setState(() => _preview = committed);
    }
  }

  void _commit(double v) {
    final prefs = AppPreferences.instance;
    prefs.setDisplayScale(v);
    prefs.previewDisplayScale.value = null;
    _dragging = false;
  }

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
                semanticFormatterCallback: (v) => l10n.displaySizeValue(
                  '${(clampDisplayScale(v) * 100).round()}',
                ),
                onChangeStart: (_) => _dragging = true,
                onChanged: (v) {
                  final next = clampDisplayScale(v);
                  if (next != _preview) {
                    setState(() => _preview = next);
                  }
                  if (_dragging) {
                    AppPreferences.instance.previewDisplayScale.value = next;
                  } else {
                    // A semantic step (screen reader) has no drag: commit.
                    _commit(next);
                  }
                },
                onChangeEnd: _commit,
              ),
            ],
          ),
          trailing: Text(l10n.displaySizeValue('$percent')),
        ),
      ],
    );
  }
}
