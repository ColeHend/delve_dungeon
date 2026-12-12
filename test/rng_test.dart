import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

// Expected values come from the JavaScript prototype in the design file.
void main() {
  test('mulberry32 matches the prototype', () {
    final r = Mulberry32(2013003182);
    const expected = [
      0.244249040494,
      0.110192073509,
      0.207366253017,
      0.410538229626,
      0.029341014801,
    ];
    for (final value in expected) {
      expect(r.next(), closeTo(value, 1e-11));
    }
  });

  test('seed 0 and the largest seed', () {
    final zero = Mulberry32(0);
    for (final value in [0.266429208685, 0.000329745701, 0.223272027448]) {
      expect(zero.next(), closeTo(value, 1e-11));
    }
    final max = Mulberry32(4294967295);
    for (final value in [0.896422614111, 0.189478256740, 0.715652678162]) {
      expect(max.next(), closeTo(value, 1e-11));
    }
  });

  test('nextInt stays in range', () {
    final r = Mulberry32(42);
    for (var i = 0; i < 1000; i++) {
      final v = r.nextInt(3, 8);
      expect(v, inInclusiveRange(3, 8));
    }
  });
}
