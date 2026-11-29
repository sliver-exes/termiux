# Vendored xterm.dart

This directory is a copy of https://github.com/leynier/xterm.dart at commit
`9bfa02d74b6c2137173bf4b32002841486ea65a8` ("fix: move scroll-region buffer
lines safely"), version 4.0.0, MIT licence (see `LICENSE`).

- Original project: xterm.dart by TerminalStudio (xuty),
  https://github.com/TerminalStudio/xterm.dart
- Fork: leynier/xterm.dart (includes the scroll-region buffer fix from
  upstream PR #227)
- Patch in this copy (pve-manager, marked `PATCH (pve-manager)` in the code):
  an opt-in `boldAsBright` option. With `TerminalView(boldAsBright: true)` a
  bold cell whose foreground is ANSI colour 0-7 is drawn with the bright
  variant 8-15, like xterm. Default is off, as upstream.
  Files: `lib/src/ui/painter.dart`, `lib/src/ui/render.dart`,
  `lib/src/terminal_view.dart`.

Everything else is unchanged.
