import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/view/session/session_kind_icon.dart';

/// One slim (48 dp) top bar shared by the terminal and SFTP screens: back, scrollable tab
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
    final b = context.b;
    Widget btn(IconData icon, Key key, String tip, VoidCallback onTap) =>
        IconButton(
          key: key,
          tooltip: tip,
          onPressed: onTap,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(
            width: AppSize.hit,
            height: AppSize.hit,
          ),
          icon: Icon(icon, size: 22, color: b.fg),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.bg,
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: SizedBox(
        height: AppSize.hit,
        child: Row(
          children: [
            btn(
              Icons.chevron_left_rounded,
              const Key('tabBack'),
              'Back',
              () => Navigator.maybePop(context),
            ),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: sessions.length,
                itemBuilder: (context, i) => _SessionTab(
                  key: ValueKey('chip_${sessions[i].id}'),
                  session: sessions[i],
                  on: sessions[i] == selected,
                  onSelect: onSelect,
                  onClose: onClose,
                ),
              ),
            ),
            btn(Icons.add_rounded, const Key('tabAdd'), 'New session', onAdd),
            if (menu != null)
              SizedBox(width: AppSize.hit, height: AppSize.hit, child: menu),
            if (menu == null) const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// One tab of the strip, drawn like `BTabBar`: 48 dp tap height, mono 12, a 2 px accent
/// underline on the selected tab. It adds what the session strip needs on
/// top of that: kind glyph, status dot, close button and a close menu.
class _SessionTab extends StatelessWidget {
  const _SessionTab({
    super.key,
    required this.session,
    required this.on,
    required this.onSelect,
    required this.onClose,
  });

  final AppSession session;
  final bool on;
  final void Function(AppSession) onSelect;
  final void Function(AppSession) onClose;

  Future<void> _closeMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final pos = RelativeRect.fromRect(
      box.localToGlobal(Offset.zero, ancestor: overlay) & const Size(1, 1),
      Offset.zero & overlay.size,
    );
    final v = await showMenu<String>(
      context: context,
      position: pos,
      items: const [
        PopupMenuItem(
          value: 'close',
          child: BMenuRow(Icons.close_rounded, 'Close tab'),
        ),
      ],
    );
    if (v == 'close') onClose(session);
  }

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final s = session;
    final sftp = s.kind == SessionKind.sftp;
    final dot = switch (s.status) {
      SessionStatus.connected => null,
      SessionStatus.connecting => b.p.warn,
      _ => b.p.bad,
    };
    final color = on ? b.fg : b.fg2;
    final status = switch (s.status) {
      SessionStatus.connected => 'connected',
      SessionStatus.connecting => 'connecting',
      SessionStatus.dropped => 'disconnected',
      SessionStatus.closed => 'closed',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: on ? b.accent : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Semantics(
                container: true,
                button: true,
                selected: on,
                label: '${s.title}, $status',
                excludeSemantics: true,
                onTap: () => onSelect(s),
                onLongPress: () => unawaited(_closeMenu(context)),
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'Close tab'): () =>
                      onClose(s),
                },
                child: InkWell(
                  key: Key('tab_${s.id}'),
                  onTap: () => onSelect(s),
                  onLongPress: () => unawaited(_closeMenu(context)),
                  splashFactory: NoSplash.splashFactory,
                  highlightColor: b.surf2,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: AppSpace.s8),
                      sessionKindGlyph(s.kind, sftp ? b.accentText : color),
                      const SizedBox(width: AppSpace.s4),
                      if (dot != null) ...[
                        Icon(Icons.circle_rounded, size: 7, color: dot),
                        const SizedBox(width: AppSpace.s4),
                      ],
                      Flexible(
                        child: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFont.mono,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: 'Close ${s.title}',
              excludeSemantics: true,
              onTap: () => onClose(s),
              child: InkWell(
                key: Key('tabClose_${s.id}'),
                onTap: () => onClose(s),
                splashFactory: NoSplash.splashFactory,
                highlightColor: b.surf2,
                child: SizedBox(
                  width: AppSize.hit,
                  height: AppSize.hit,
                  child: Icon(Icons.close_rounded, size: 14, color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
