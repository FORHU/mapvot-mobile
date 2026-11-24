// SAMPLE DATA helpers. mapvot-api has no links, link votes or link voices yet, so those
// counts are generated per link from a seeded hash: stable between refreshes, and marked
// with a "Sample" tag in the UI. Same generator as mapvot-web.

import 'dart:ui' show Color;

/// Colour for each feeling a voice can carry.
const emo = <String, Color>{
  'Angry': Color(0xFFE8553A),
  'Frustrated': Color(0xFFE9792F),
  'Worried': Color(0xFFD9A21B),
  'Hopeful': Color(0xFF1FA97C),
  'Relieved': Color(0xFF3E8EF7),
};

/// FNV-1a seed + xorshift, so the same story always gets the same sample numbers.
double Function() seeded(String str) {
  const mask = 0xFFFFFFFF;
  var h = 2166136261;
  for (final c in str.codeUnits) {
    h ^= c;
    h = (h * 16777619) & mask;
  }
  return () {
    h = (h ^ (h << 13)) & mask;
    h ^= h >> 17;
    h = (h ^ (h << 5)) & mask;
    return (h % 10000) / 10000;
  };
}
