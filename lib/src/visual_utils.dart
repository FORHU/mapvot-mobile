// Stable variation for decorative gradients and animation timing only.
double Function() visualRandom(String str) {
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
