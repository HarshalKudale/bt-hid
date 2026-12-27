/// Helpers for typing longer text (snippets and voice typing) over the
/// Bluetooth keyboard, which can only send what a US keyboard layout types.
library;

/// Swaps look-alike characters that phones insert (curly quotes, long dashes,
/// non-breaking spaces) for the plain ones a keyboard can type, and turns
/// Windows line endings into single new lines.
String normalizeForTyping(String text) {
  const swaps = {
    '\u2018': "'", '\u2019': "'", '\u201A': "'", '\u2032': "'",
    '\u201C': '"', '\u201D': '"', '\u201E': '"', '\u2033': '"',
    '\u2013': '-', '\u2014': '-', '\u2212': '-', '\u2010': '-', '\u2011': '-',
    '\u2026': '...',
    '\u00A0': ' ', '\u2007': ' ', '\u202F': ' ', '\u2009': ' ', '\u200A': ' ',
    '\u200B': '', '\uFEFF': '',
  };
  final out = StringBuffer();
  final t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  for (final ch in t.split('')) {
    out.write(swaps[ch] ?? ch);
  }
  return out.toString();
}

/// True when the Bluetooth keyboard can type [ch] on a host set to US English.
bool canType(String ch) {
  if (ch == '\n' || ch == '\t') return true;
  if (ch.length != 1) return false;
  final c = ch.codeUnitAt(0);
  return c >= 0x20 && c <= 0x7E;
}

/// The distinct characters in [text] that can't be typed, in order of first use.
List<String> untypable(String text) {
  final seen = <String>{};
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (!canType(ch)) seen.add(ch);
  }
  return seen.toList();
}

/// A short note listing characters that will be skipped, or null if none.
String? untypableNote(String text) {
  final bad = untypable(text);
  if (bad.isEmpty) return null;
  final shown = bad.take(8).map((c) => c == ' ' ? 'space' : c).join(' ');
  final more = bad.length > 8 ? ' and ${bad.length - 8} more' : '';
  return 'These characters can\'t be typed over Bluetooth on a US layout and will be skipped: $shown$more';
}

/// Joins a new spoken phrase onto text already sent or written.
String joinPhrase(String before, String phrase) {
  final p = phrase.trim();
  if (p.isEmpty) return before;
  if (before.isEmpty || before.endsWith(' ') || before.endsWith('\n')) return before + p;
  return '$before $p';
}

/// How fast longer text is typed, in milliseconds per character.
enum TypingSpeed {
  normal(24, 'Normal'),
  careful(60, 'Careful'),
  slow(120, 'Slow');

  const TypingSpeed(this.intervalMs, this.label);
  final int intervalMs;
  final String label;

  static TypingSpeed byName(String? name) =>
      TypingSpeed.values.firstWhere((s) => s.name == name, orElse: () => TypingSpeed.normal);
}
