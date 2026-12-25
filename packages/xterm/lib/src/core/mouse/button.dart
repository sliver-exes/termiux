enum TerminalMouseButton {
  left(id: 0),

  middle(id: 1),

  right(id: 2),

  wheelUp(id: 64 + 0, isWheel: true),

  wheelDown(id: 64 + 1, isWheel: true),

  wheelLeft(id: 64 + 2, isWheel: true),

  wheelRight(id: 64 + 3, isWheel: true),
  ;

  /// The id that is used to report a button press or release to the terminal.
  ///
  /// Wheel buttons are reported as 64 (up), 65 (down), 66 (left) and 67
  /// (right): bit 6 marks a wheel event and the low two bits pick the
  /// direction. Bit 2 (value 4) is the Shift modifier, so it must stay clear.
  /// PATCH (termiux): was 64 + 4..7 (xterm.dart PR #238).
  final int id;

  /// Whether this button is a mouse wheel button.
  final bool isWheel;

  const TerminalMouseButton({required this.id, this.isWheel = false});
}
