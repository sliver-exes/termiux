import 'dart:math';

enum PassphraseStrength { tooShort, weak, fair, good, strong }

const minPassphraseLength = 8;

/// Rough entropy estimate (character classes x length, penalising a single
/// repeated character). A hint only; the vault KDF is what slows guessing.
double passphraseBits(String s) {
  if (s.isEmpty) {
    return 0;
  }
  var pool = 0;
  if (s.contains(RegExp('[a-z]'))) pool += 26;
  if (s.contains(RegExp('[A-Z]'))) pool += 26;
  if (s.contains(RegExp('[0-9]'))) pool += 10;
  if (s.contains(RegExp('[^A-Za-z0-9]'))) pool += 33;
  final distinct = s.runes.toSet().length;
  final effective = min(s.length, distinct * 2);
  return effective * (log(max(pool, 2)) / ln2);
}

PassphraseStrength passphraseStrength(String s) {
  if (s.length < minPassphraseLength) {
    return PassphraseStrength.tooShort;
  }
  final bits = passphraseBits(s);
  if (bits < 40) return PassphraseStrength.weak;
  if (bits < 60) return PassphraseStrength.fair;
  if (bits < 80) return PassphraseStrength.good;
  return PassphraseStrength.strong;
}

String passphraseHint(PassphraseStrength s) => switch (s) {
  PassphraseStrength.tooShort => 'Use at least $minPassphraseLength characters',
  PassphraseStrength.weak => 'Weak: add words or length',
  PassphraseStrength.fair => 'Fair: longer is better',
  PassphraseStrength.good => 'Good',
  PassphraseStrength.strong => 'Strong',
};
