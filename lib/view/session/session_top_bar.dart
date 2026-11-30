import 'package:flutter/material.dart';
import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/view/session/session_kind_icon.dart';

/// One slim (40 dp) top bar shared by the terminal and SFTP screens: back, scrollable tab
/// chips (active highlighted, x to close, long-press for a close menu), "+"
/// and the menu. Replaces the old bottom strip so the terminal gets the
/// whole remaining height.
class SessionTopBar extends StatelessWidget {
  const SessionTopBar({
    super.key,
    required this.sessions,
    required this.selected,
    required this.onSelect,
    required this.onClose,
    required this.onAdd,
    this.menu,
  });
  final List<AppSession> sessions;
  final AppSession selected;
  final void Function(AppSession) onSelect;
  final void Function(AppSession) onClose;
  final VoidCallback onAdd;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = context.tx.text;
    final muted = context.tx.muted;
    Widget btn(Widget icon, Key key, String tip, VoidCallback onTap) =>
        IconButton(
          key: key,
          tooltip: tip,
          onPressed: onTap,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: icon,
        );
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            btn(
              Icon(Icons.chevron_left_rounded, size: 22, color: fg),
              const Key('tabBack'),
              'Back',
              () => Navigator.maybePop(context),
            ),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [for (final s in sessions) _chip(context, s, fg, muted)],
              ),
            ),
            btn(
              Icon(Icons.add_rounded, size: 22, color: fg),
              const Key('tabAdd'),
              'New session',
              onAdd,
            ),
            if (menu != null) SizedBox(width: 36, height: 36, child: menu),
            if (menu == null) const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, AppSession s, Color fg, Color muted) {
    final scheme = Theme.of(context).colorScheme;
    final on = s == selected;
    final sftp = s.kind == SessionKind.sftp;
    final dot = switch (s.status) {
      SessionStatus.connected => null,
      SessionStatus.connecting => scheme.tertiary,
      _ => scheme.error,
    };
    return AnimatedSize(
      key: ValueKey('chip_${s.id}'),
      duration: txDuration(context, 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerLeft,
      child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
      child: Material(
        color: on
            ? scheme.surfaceContainerHighest
            : (sftp
                  ? context.tx.accent.withValues(alpha: 0.08)
                  : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: Key('tab_${s.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => onSelect(s),
          onLongPress: () async {
            final box = context.findRenderObject() as RenderBox?;
            final overlay =
                Overlay.of(context).context.findRenderObject() as RenderBox?;
            if (box == null || overlay == null) return;
            final pos = RelativeRect.fromRect(
              box.localToGlobal(Offset.zero, ancestor: overlay) &
                  const Size(1, 1),
              Offset.zero & overlay.size,
            );
            final v = await showMenu<String>(
              context: context,
              position: pos,
              items: const [
                PopupMenuItem(
                  value: 'close',
                  child: TxMenuRow(Icons.close_rounded, 'Close tab'),
                ),
              ],
            );
            if (v == 'close') onClose(s);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 8),
                sessionKindGlyph(
                  s.kind,
                  sftp ? context.tx.accentText : (on ? fg : muted),
                ),
                const SizedBox(width: 4),
                if (dot != null) ...[
                  Icon(Icons.circle_rounded, size: 7, color: dot),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: on ? fg : muted,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                InkWell(
                  key: Key('tabClose_${s.id}'),
                  onTap: () => onClose(s),
                  child: SizedBox(
                    width: 26,
                    height: 30,
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: on ? fg : muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
