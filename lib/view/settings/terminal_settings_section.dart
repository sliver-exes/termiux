import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/terminal_visuals.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';

String terminalThemeLabel(AppLocalizations l10n, TerminalThemeChoice c) =>
    switch (c) {
      TerminalThemeChoice.terminalBlack => l10n.terminalThemeBlack,
      TerminalThemeChoice.ubuntu => l10n.terminalThemeUbuntu,
      TerminalThemeChoice.dark => l10n.terminalThemeDark,
      TerminalThemeChoice.app => l10n.terminalThemeApp,
    };

/// Small "user@host:~$" sample drawn with the chosen palette.
class TerminalThemePreview extends StatelessWidget {
  const TerminalThemePreview({super.key, required this.choice});

  final TerminalThemeChoice choice;

  @override
  Widget build(BuildContext context) {
    final theme = buildTerminalThemeFor(choice, Theme.of(context).colorScheme);
    final base = TextStyle(
      fontFamily: 'monospace',
      fontSize: 11,
      color: theme.foreground,
    );
    return Container(
      key: Key('terminalPreview_${choice.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(
              text: 'user@host',
              style: TextStyle(
                color: theme.brightGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
            const TextSpan(text: ':'),
            TextSpan(
              text: '~',
              style: TextStyle(
                color: theme.brightBlue,
                fontWeight: FontWeight.bold,
              ),
            ),
            const TextSpan(text: r'$ '),
          ],
        ),
      ),
    );
  }
}

class TerminalSettingsSection extends StatefulWidget {
  const TerminalSettingsSection({super.key});

  @override
  State<TerminalSettingsSection> createState() =>
      _TerminalSettingsSectionState();
}

class _TerminalSettingsSectionState extends State<TerminalSettingsSection> {
  final _repo = AppSettingsRepository.instance;
  var _choice = TerminalThemeChoice.terminalBlack;
  var _brightBold = true;
  var _font = TerminalFont.defaultFont;
  var _fontSize = terminalFontSizeDefault;
  var _scrollback = terminalScrollbackDefault;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final choice = await _repo.getTerminalTheme();
      final brightBold = await _repo.getBrightBold();
      final font = await _repo.getTerminalFont();
      final fontSize = await _repo.getTerminalFontSize();
      final scrollback = await _repo.getTerminalScrollback();
      if (mounted) {
        setState(() {
          _choice = choice;
          _brightBold = brightBold;
          _font = font;
          _fontSize = fontSize;
          _scrollback = scrollback;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  Future<void> _pick() async {
    final l10n = context.l10n;
    final picked = await showGlassDialog<TerminalThemeChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.terminalThemeSetting),
        children: [
          for (final c in TerminalThemeChoice.values)
            ListTile(
              title: Text(terminalThemeLabel(l10n, c)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TerminalThemePreview(choice: c),
                ),
              ),
              trailing: c == _choice ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(c),
            ),
        ],
      ),
    );
    if (picked == null || picked == _choice) {
      return;
    }
    setState(() => _choice = picked);
    await _repo.setTerminalTheme(picked);
  }

  String _fontLabel(TerminalFont f) => switch (f) {
    TerminalFont.ubuntuMono => 'Ubuntu Mono',
    TerminalFont.jetBrainsMono => 'JetBrains Mono',
    TerminalFont.firaCode => 'Fira Code',
    TerminalFont.sourceCodePro => 'Source Code Pro',
    TerminalFont.system => context.l10n.terminalFontSystem,
  };

  Future<void> _pickFont() async {
    final l10n = context.l10n;
    final picked = await showGlassDialog<TerminalFont>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.terminalFontSetting),
        children: [
          for (final f in TerminalFont.values)
            ListTile(
              key: Key('terminalFont_${f.name}'),
              title: Text(_fontLabel(f)),
              subtitle: Text(
                l10n.terminalFontPreview,
                style: TextStyle(fontFamily: f.family, fontSize: 13),
              ),
              trailing: f == _font ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(f),
            ),
        ],
      ),
    );
    if (picked == null || picked == _font) {
      return;
    }
    setState(() => _font = picked);
    await _repo.setTerminalFont(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          child: ListTile(
            key: const Key('terminalThemeTile'),
            leading: const Icon(Icons.terminal_rounded),
            title: Text(l10n.terminalThemeSetting),
            subtitle: Text(terminalThemeLabel(l10n, _choice)),
            trailing: TerminalThemePreview(choice: _choice),
            onTap: _pick,
          ),
        ),
        const SizedBox(height: 8),
        GlassCard(
          child: ListTile(
            key: const Key('terminalFontTile'),
            leading: const Icon(Icons.font_download_outlined),
            title: Text(l10n.terminalFontSetting),
            subtitle: Text(_fontLabel(_font)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickFont,
          ),
        ),
        const SizedBox(height: 8),
        GlassCard(
          child: ListTile(
            leading: const Icon(Icons.format_size_rounded),
            title: Text(l10n.terminalFontSizeSetting),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.terminalFontSizeSubtitle),
                Slider(
                  key: const Key('terminalFontSizeSlider'),
                  min: terminalFontSizeMin,
                  max: terminalFontSizeMax,
                  divisions: (terminalFontSizeMax - terminalFontSizeMin)
                      .round(),
                  value: _fontSize,
                  label: l10n.terminalFontSizeValue(
                    _fontSize.round().toString(),
                  ),
                  onChanged: (v) => setState(() => _fontSize = v),
                  onChangeEnd: (v) => unawaited(_repo.setTerminalFontSize(v)),
                ),
              ],
            ),
            trailing: Text(
              l10n.terminalFontSizeValue(_fontSize.round().toString()),
            ),
          ),
        ),
        const SizedBox(height: 8),
        GlassCard(
          child: ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(l10n.terminalScrollbackSetting),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.terminalScrollbackSubtitle),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  key: const Key('terminalScrollbackButtons'),
                  showSelectedIcon: false,
                  segments: [
                    for (final n in terminalScrollbackOptions)
                      ButtonSegment(value: n, label: Text('$n')),
                  ],
                  selected: {_scrollback},
                  onSelectionChanged: (v) {
                    setState(() => _scrollback = v.first);
                    unawaited(_repo.setTerminalScrollback(v.first));
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: AppPreferences.instance,
          builder: (context, _) {
            final prefs = AppPreferences.instance;
            return Column(
              children: [
                GlassCard(
                  child: SwitchListTile(
                    key: const Key('keepScreenOnSwitch'),
                    secondary: const Icon(Icons.brightness_high_rounded),
                    title: const Text('Keep screen on'),
                    subtitle: const Text('While a terminal is open'),
                    value: prefs.keepScreenOn,
                    onChanged: prefs.setKeepScreenOn,
                  ),
                ),
                const SizedBox(height: 8),
                GlassCard(
                  child: ListTile(
                    leading: const Icon(Icons.screen_rotation_rounded),
                    title: const Text('Orientation'),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SegmentedButton<String>(
                        key: const Key('terminalOrientationButtons'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'auto', label: Text('Auto')),
                          ButtonSegment(
                            value: 'portrait',
                            label: Text('Portrait'),
                          ),
                          ButtonSegment(
                            value: 'landscape',
                            label: Text('Landscape'),
                          ),
                        ],
                        selected: {prefs.orientation},
                        onSelectionChanged: (v) => prefs.setOrientation(v.first),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        GlassCard(
          child: SwitchListTile(
            key: const Key('brightBoldSwitch'),
            secondary: const Icon(Icons.format_bold_rounded),
            title: Text(l10n.brightBoldSetting),
            subtitle: Text(l10n.brightBoldSettingSubtitle),
            value: _brightBold,
            onChanged: (v) {
              setState(() => _brightBold = v);
              unawaited(_repo.setBrightBold(v));
            },
          ),
        ),
      ],
    );
  }
}
