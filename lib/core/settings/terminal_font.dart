/// Fonts offered for the terminal. All but [system] are bundled in the APK
/// (see assets/fonts/FONTS.md); nothing is downloaded at runtime.
enum TerminalFont {
  ubuntuMono('UbuntuMono'),
  jetBrainsMono('JetBrainsMono'),
  firaCode('FiraCode'),
  sourceCodePro('SourceCodePro'),
  system('monospace');

  const TerminalFont(this.family);

  /// Flutter font family name, as registered in pubspec.yaml.
  final String family;

  static const defaultFont = TerminalFont.ubuntuMono;

  static TerminalFont fromName(String? name) {
    for (final f in values) {
      if (f.name == name) {
        return f;
      }
    }
    return defaultFont;
  }
}

const double terminalFontSizeMin = 8;
const double terminalFontSizeMax = 28;
const double terminalFontSizeDefault = 13;

double clampTerminalFontSize(double size) {
  if (size.isNaN) {
    return terminalFontSizeDefault;
  }
  return size.clamp(terminalFontSizeMin, terminalFontSizeMax).toDouble();
}

/// Font size after a pinch of [scale] (1.0 = no change) that started at
/// [startSize]. Snapped to half points and clamped to the allowed range.
double zoomedTerminalFontSize(double startSize, double scale) {
  final raw = clampTerminalFontSize(startSize * scale);
  return (raw * 2).round() / 2;
}

/// Scrollback choices for the terminal.
const terminalScrollbackOptions = <int>[1000, 5000, 10000];
const terminalScrollbackDefault = 5000;

int sanitizeScrollback(int? value) => terminalScrollbackOptions.contains(value)
    ? value!
    : terminalScrollbackDefault;

/// App-wide "Display size" range (percent).
const double displayScaleMin = 0.85;
const double displayScaleMax = 1.30;

double clampDisplayScale(double value) {
  if (value.isNaN) {
    return 1;
  }
  return value.clamp(displayScaleMin, displayScaleMax).toDouble();
}
