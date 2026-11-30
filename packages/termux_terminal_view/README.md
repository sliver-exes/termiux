# termux_terminal_view

Termux's own terminal (emulator and `TerminalView`, Apache-2.0, see `NOTICE`)
as a Flutter Android platform view, for a *remote* byte stream: there is no pty
and no JNI subprocess. Dart writes remote output in; keystrokes, pastes and the
emulator's own replies come back out.

Credits: Termux, https://github.com/termux/termux-app, v0.118.3
(`5b657c6adf4304e5198951ce815fe0205dcac29c`), modules `terminal-emulator` and
`terminal-view`, Apache License 2.0, built on Terminal Emulator for Android
(jackpal / AOSP). Changes are listed in `NOTICE`.

## Use

```dart
final controller = TermuxTerminalController(
  config: TermuxTerminalConfig(fontSize: 13, typefaceAsset: 'assets/fonts/UbuntuMono-Regular.ttf'),
);
controller.onInput.listen(remote.write);        // Uint8List, UTF-8
controller.onResize.listen((s) => remote.resize(s.cols, s.rows));
remote.output.listen(controller.write);         // Uint8List
// widget:
TermuxTerminalView(controller: controller)
```

Controller: `write`, `onInput`, `onResize`, `setFontSize`, `setTypeface`,
`setColors`, `setCursorStyle`, `setCursorBlinkRate`, `setBoldAsBright`,
`setBell`, `sendKey` (Termux `KeyHandler`), `setModifiers` (sticky Ctrl/Alt),
`copySelection`, `paste`, `scrollToBottom`, `onSelectionChanged`,
`onFontSizeChanged` (pinch zoom), `showKeyboard`/`hideKeyboard`.

Native behaviour is Termux's: long-press selection with drag handles, floating
Copy / Paste / More (Select URL, Share text, Reset), fling scrolling, pinch
zoom, mouse/touch reporting, bell (vibrate by default), IME via
`TerminalView.onCreateInputConnection`. Volume keys are not arrows.

Android only; on other platforms the widget is an empty box (keep your xterm
view there). Hybrid Composition is used: the selection handles, floating menu
and soft keyboard are real Android windows.

## Layout

- `android/src/main/java/com/termux/{terminal,view}`: vendored Termux sources
- `.../terminal/RemoteTerminalSession.java`: the session with no pty
- `.../com/sliverexes/termux_terminal_view/`: plugin, platform view, clients
- `lib/`: `TermuxTerminalController`, `TermuxTerminalView`, config types
- `test/`, `android/src/test/`: Dart and JUnit tests

## Reusing in another app

Copy this directory, add `termux_terminal_view: {path: ...}`, and wire
`write`/`onInput`/`onResize` to your transport. See Termiux's
`lib/terminal/terminal_screen.dart` and `termux_glue.dart` for a complete
example (sticky Ctrl/Alt bar, theme and font mapping).
