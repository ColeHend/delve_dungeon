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
    var t = _imul(_state ^ (_state >> 15), 1 | _state);
    t = ((t + _imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t;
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

  /// 32-bit multiply, low 32 bits, unsigned. Works in 16-bit halves so no
  /// intermediate value passes 2^53, which keeps Flutter web exact.
  static int _imul(int a, int b) {
    final aHi = (a >> 16) & 0xFFFF;
    final aLo = a & 0xFFFF;
    final bHi = (b >> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final cross = ((aHi * bLo + aLo * bHi) & 0xFFFF) << 16;
    return (aLo * bLo + cross) & 0xFFFFFFFF;
  }
}
