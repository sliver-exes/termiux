import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/terminal_visuals.dart';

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

/// Awaits a settings write and shows a snackbar when it fails, so the UI never
/// silently disagrees with storage.
Future<void> _guardedWrite(
  BuildContext context,
  Future<void> Function() write,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await write();
  } on Object {
    messenger?.showSnackBar(
      const SnackBar(content: Text('Could not save the setting')),
    );
  }
}

/// Terminal theme, font and font size: the content of Font & colours.
class FontColoursSection extends StatefulWidget {
  const FontColoursSection({super.key});

  @override
  State<FontColoursSection> createState() => _FontColoursSectionState();
}

class _FontColoursSectionState extends State<FontColoursSection> {
  final _repo = AppSettingsRepository.instance;
  var _choice = TerminalThemeChoice.terminalBlack;
  var _font = TerminalFont.defaultFont;
  var _fontSize = terminalFontSizeDefault;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final choice = await _repo.getTerminalTheme();
      final font = await _repo.getTerminalFont();
      final fontSize = await _repo.getTerminalFontSize();
      if (mounted) {
        setState(() {
          _choice = choice;
          _font = font;
          _fontSize = fontSize;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  /// Runs a preference write; a failure is reported instead of left unhandled.
  Future<void> _save(Future<void> Function() write) =>
      _guardedWrite(context, write);

  Future<void> _pick() async {
    final l10n = context.l10n;
    final picked = await showBDialog<TerminalThemeChoice>(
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
    await _save(() => _repo.setTerminalTheme(picked));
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
    final picked = await showBDialog<TerminalFont>(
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
    await _save(() => _repo.setTerminalFont(picked));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SettingsGroup(
      children: [
        ListTile(
          key: const Key('terminalThemeTile'),
          leading: const BLeadingIcon(Icons.terminal_rounded),
          title: Text(l10n.terminalThemeSetting),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(terminalThemeLabel(l10n, _choice)),
              const SizedBox(height: 6),
              TerminalThemePreview(choice: _choice),
            ],
          ),
          onTap: _pick,
        ),
        ListTile(
          key: const Key('terminalFontTile'),
          leading: const BLeadingIcon(Icons.font_download_rounded),
          title: Text(l10n.terminalFontSetting),
          subtitle: Text(_fontLabel(_font)),
          trailing: const BLeadingIcon(Icons.chevron_right_rounded, size: 24),
          onTap: _pickFont,
        ),
        ListTile(
          leading: const BLeadingIcon(Icons.format_size_rounded),
          title: Text(l10n.terminalFontSizeSetting),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.terminalFontSizeSubtitle),
              Slider(
                key: const Key('terminalFontSizeSlider'),
                min: terminalFontSizeMin,
                max: terminalFontSizeMax,
                divisions: (terminalFontSizeMax - terminalFontSizeMin).round(),
                value: _fontSize,
                label: l10n.terminalFontSizeValue(_fontSize.round().toString()),
                onChanged: (v) => setState(() => _fontSize = v),
                onChangeEnd: (v) =>
                    unawaited(_save(() => _repo.setTerminalFontSize(v))),
              ),
            ],
          ),
          trailing: Text(
            l10n.terminalFontSizeValue(_fontSize.round().toString()),
          ),
        ),
      ],
    );
  }
}

String terminalFontLabel(AppLocalizations l10n, TerminalFont f) => switch (f) {
  TerminalFont.ubuntuMono => 'Ubuntu Mono',
  TerminalFont.jetBrainsMono => 'JetBrains Mono',
  TerminalFont.firaCode => 'Fira Code',
  TerminalFont.sourceCodePro => 'Source Code Pro',
  TerminalFont.system => l10n.terminalFontSystem,
};

/// The Terminal block of the settings list: Font & colours (drills in), keep
/// screen on, orientation, bright bold colours and the scrollback size.
class TerminalSettingsRows extends StatefulWidget {
  const TerminalSettingsRows({super.key});

  @override
  State<TerminalSettingsRows> createState() => _TerminalSettingsRowsState();
}

class _TerminalSettingsRowsState extends State<TerminalSettingsRows> {
  final _repo = AppSettingsRepository.instance;
  var _choice = TerminalThemeChoice.terminalBlack;
  var _brightBold = true;
  var _remoteClipboard = true;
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
      final remoteClipboard = await _repo.getRemoteClipboard();
      final font = await _repo.getTerminalFont();
      final fontSize = await _repo.getTerminalFontSize();
      final scrollback = await _repo.getTerminalScrollback();
      if (mounted) {
        setState(() {
          _choice = choice;
          _brightBold = brightBold;
          _remoteClipboard = remoteClipboard;
          _font = font;
          _fontSize = fontSize;
          _scrollback = scrollback;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  Future<void> _openFont() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsSubPage(
          title: 'Font & colours',
          child: FontColoursSection(),
        ),
      ),
    );
    if (mounted) {
      unawaited(_load());
    }
  }

  Future<void> _pickScrollback() async {
    final picked = await showBDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Terminal back buffer size'),
        children: [
          for (final n in terminalScrollbackOptions)
            ListTile(
              key: Key('scrollback_$n'),
              title: Text('$n lines'),
              trailing: n == _scrollback
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(n),
            ),
        ],
      ),
    );
    if (!mounted || picked == null || picked == _scrollback) {
      return;
    }
    setState(() => _scrollback = picked);
    await _guardedWrite(context, () => _repo.setTerminalScrollback(picked));
  }

  static const _orientations = {
    'auto': 'Auto',
    'portrait': 'Portrait',
    'landscape': 'Landscape',
  };

  static const _extraKeys = {
    'auto': 'Auto (with on-screen keyboard)',
    'always': 'Always',
    'never': 'Never',
  };

  Future<void> _pickExtraKeys(AppPreferences prefs) async {
    final picked = await showBDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Extra keys bar'),
        children: [
          for (final e in _extraKeys.entries)
            ListTile(
              key: Key('extraKeys_${e.key}'),
              title: Text(e.value),
              trailing: e.key == prefs.extraKeysBar
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(e.key),
            ),
        ],
      ),
    );
    if (picked != null) {
      prefs.setExtraKeysBar(picked);
    }
  }

  Future<void> _pickOrientation(AppPreferences prefs) async {
    final picked = await showBDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Orientation'),
        children: [
          for (final e in _orientations.entries)
            ListTile(
              key: Key('orientation_${e.key}'),
              title: Text(e.value),
              trailing: e.key == prefs.orientation
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(e.key),
            ),
        ],
      ),
    );
    if (picked != null) {
      prefs.setOrientation(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: AppPreferences.instance,
      builder: (context, _) {
        final prefs = AppPreferences.instance;
        return SettingsGroup(
          title: 'Terminal',
          children: [
            SettingsRow(
              key: const Key('fontColoursRow'),
              icon: Icons.text_fields_rounded,
              title: 'Font & colours',
              summary:
                  '${terminalThemeLabel(l10n, _choice)}/${_fontSize.round()}/'
                  '${terminalFontLabel(l10n, _font)}',
              chevron: true,
              onTap: _openFont,
            ),
            SettingsSwitchRow(
              key: const Key('fullscreenTerminalSwitch'),
              icon: Icons.fullscreen_rounded,
              title: 'Fullscreen terminal',
              summary: 'Hide the status and navigation bars',
              value: prefs.fullscreenTerminal,
              onChanged: prefs.setFullscreenTerminal,
            ),
            SettingsSwitchRow(
              key: const Key('keepScreenOnSwitch'),
              icon: Icons.light_mode_rounded,
              title: 'Keep screen on',
              summary: 'While a terminal is open',
              value: prefs.keepScreenOn,
              onChanged: prefs.setKeepScreenOn,
            ),
            SettingsRow(
              key: const Key('extraKeysBarTile'),
              icon: Icons.keyboard_rounded,
              title: 'Extra keys bar',
              summary: _extraKeys[prefs.extraKeysBar] ?? 'Always',
              onTap: () => _pickExtraKeys(prefs),
            ),
            SettingsRow(
              key: const Key('terminalOrientationTile'),
              icon: Icons.screen_rotation_rounded,
              title: 'Orientation',
              summary: _orientations[prefs.orientation] ?? 'Auto',
              onTap: () => _pickOrientation(prefs),
            ),
            SettingsSwitchRow(
              key: const Key('brightBoldSwitch'),
              icon: Icons.format_bold_rounded,
              title: l10n.brightBoldSetting,
              value: _brightBold,
              onChanged: (v) {
                setState(() => _brightBold = v);
                unawaited(_guardedWrite(context, () => _repo.setBrightBold(v)));
              },
            ),
            SettingsSwitchRow(
              key: const Key('remoteClipboardSwitch'),
              icon: Icons.content_paste_go_rounded,
              title: 'Allow servers to copy to clipboard',
              summary: 'tmux and vim yanks; each copy is announced',
              value: _remoteClipboard,
              onChanged: (v) {
                setState(() => _remoteClipboard = v);
                unawaited(
                  _guardedWrite(context, () => _repo.setRemoteClipboard(v)),
                );
              },
            ),
            SettingsRow(
              key: const Key('terminalScrollbackTile'),
              icon: Icons.history_rounded,
              title: 'Terminal back buffer size',
              summary: '$_scrollback lines',
              onTap: _pickScrollback,
            ),
          ],
        );
      },
    );
  }
}
