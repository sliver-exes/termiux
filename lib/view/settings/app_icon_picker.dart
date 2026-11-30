import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

/// Native side: launcher activity-alias switch (MainActivity.kt).
const appIconChannel = MethodChannel('termiux/app_icon');

/// Settings > Appearance > "App icon". Android only; icon 1 is the default.
class AppIconPicker extends StatefulWidget {
  const AppIconPicker({super.key, this.channel = appIconChannel});

  final MethodChannel channel;

  @override
  State<AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<AppIconPicker> {
  int _selected = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await widget.channel.invokeMethod<int>('get');
      if (mounted && (v == 1 || v == 2)) setState(() => _selected = v!);
    } on PlatformException catch (_) {} on MissingPluginException catch (_) {}
  }

  Future<void> _pick(int icon) async {
    if (icon == _selected) return;
    lightHaptic();
    final before = _selected;
    setState(() => _selected = icon);
    try {
      await widget.channel.invokeMethod<void>('set', {'icon': icon});
    } on PlatformException catch (_) {
      if (mounted) setState(() => _selected = before);
    } on MissingPluginException catch (_) {
      if (mounted) setState(() => _selected = before);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return TxCard(
      margin: const EdgeInsets.only(bottom: Tx.s12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const TxLeading(Icons.apps_rounded),
                const SizedBox(width: 16),
                Text(
                  'App icon',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final i in const [1, 2])
                  ChoiceChip(
                    key: Key('appIcon_$i'),
                    avatar: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        'assets/app_icons/icon_$i.png',
                        width: 28,
                        height: 28,
                        errorBuilder: (_, _, _) => const SizedBox(width: 28),
                      ),
                    ),
                    label: Text(i == 1 ? 'Prompt' : 'Brackets'),
                    selected: _selected == i,
                    onSelected: (_) => _pick(i),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
