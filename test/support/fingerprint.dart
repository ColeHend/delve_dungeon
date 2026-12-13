import 'package:delve_dungeon/delve_dungeon.dart';

/// Everything a layout holds, as text: rooms, grid, openings (every field),
/// traps and stairs.
String layoutText(DungeonLayout l) {
  final b = StringBuffer('${l.width}x${l.height} req ${l.requestedRooms}\n');
  for (final r in l.rooms) {
    b.writeln('room ${r.index} ${r.number} ${r.x},${r.y} '
        '${r.width}x${r.height} ${r.kind.name}');
  }
  for (var y = 0; y < l.height; y++) {
    b.writeln([for (var x = 0; x < l.width; x++) l.cellAt(x, y)].join(','));
  }
  final keys = l.openings.keys.toList()..sort();
  for (final k in keys) {
    final o = l.openings[k]!;
    b.writeln('open $k ${o.x},${o.y} ${o.vertical} ${o.roomIndex} '
        '${o.onLoop} ${o.type.name}');
  }
  b.writeln('traps ${l.traps}');
  b.writeln('stairs ${l.stairs}');
  return b.toString();
}

/// Loot as text: score, terms, rarities, count, items, gold and formula.
String lootText(LootResult r) => '${r.score} '
    '${r.terms.map((t) => '${t.label}=${t.value}').join(',')} '
    '${r.scoreRarity.name} ${r.cap?.name} ${r.topRarity.name} '
    '${r.rolledCount} ${r.items} ${r.deadEnd} ${r.gold} ${r.goldFormula}';

/// 32-bit FNV-1a over the UTF-16 code units of [text].
int fnv1a(String text) {
  var h = 0x811C9DC5;
  for (final c in text.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// 600 one-floor settings: seeds 1..200 x rooms {1, 2, 8}, with size,
/// danger, CR and modifiers varying by seed.
List<DungeonParams> fingerprintParams() => [
      for (var seed = 1; seed <= 200; seed++)
        for (final rooms in const [1, 2, 8])
          DungeonParams(
            seed: seed,
            rooms: rooms,
            size: DungeonSize.values[seed % 5],
            danger: Danger.values[(seed ~/ 5) % 5],
            cr: 1 + seed % 30,
            boss: seed % 3 != 0,
            noCombat: seed % 4 == 0,
            deadEnd: seed % 7 == 0,
            gridWidth: 20 + seed % 17,
            gridHeight: 20 + seed % 11,
            lootNonce: seed % 3,
          ),
    ];
