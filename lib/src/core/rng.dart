/// Seeded pseudo-random numbers (mulberry32).
///
/// The same seed gives the same sequence on every platform (VM, AOT and web)
/// and the same numbers as the JavaScript prototype in the design file, so a
/// seed shared between the two builds the same dungeon.
class Mulberry32 {
  Mulberry32(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  /// The next double in [0, 1).
  double next() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = imul(_state ^ (_state >> 15), 1 | _state);
    t = ((t + imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t;
    return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  /// An integer in [lo, hi], both inclusive.
  int nextInt(int lo, int hi) => lo + (next() * (hi - lo + 1)).floor();

  /// Shuffles [list] in place (Fisher-Yates, from the end) and returns it.
  List<T> shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = (next() * (i + 1)).floor();
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
    return list;
  }

  /// 32-bit multiply, low 32 bits, unsigned (JavaScript's `Math.imul`, read
  /// unsigned). Works in 16-bit halves so no intermediate value passes 2^53,
  /// which keeps Flutter web exact.
  static int imul(int a, int b) {
    final aHi = (a >> 16) & 0xFFFF;
    final aLo = a & 0xFFFF;
    final bHi = (b >> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final cross = ((aHi * bLo + aLo * bHi) & 0xFFFF) << 16;
    return (aLo * bLo + cross) & 0xFFFFFFFF;
  }
}

/// The seed for floor [floor] (0 is the top floor) of a dungeon with [seed].
///
/// Floor 0 uses the dungeon's seed itself, so a one-floor dungeon is built
/// exactly as before floors existed. Deeper floors mix the floor number in
/// with a 32-bit hash finaliser. Only `&`, `^`, `>>` on values below 2^32
/// and [Mulberry32.imul] are used, so the result is exact on the web too.
int floorSeed(int seed, int floor) {
  if (floor == 0) return seed & 0xFFFFFFFF;
  var h = (seed + Mulberry32.imul(floor, 0x9E3779B9)) & 0xFFFFFFFF;
  h ^= h >> 16;
  h = Mulberry32.imul(h, 0x85EBCA6B);
  h ^= h >> 13;
  h = Mulberry32.imul(h, 0xC2B2AE35);
  h ^= h >> 16;
  return h & 0xFFFFFFFF;
}
