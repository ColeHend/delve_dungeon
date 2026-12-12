import 'dart:math' as math;

import 'models.dart';
import 'rng.dart';

/// Builds a dungeon map from a seed. Same inputs, same map, every time.
///
/// Steps, in order (the order matters for seed compatibility):
/// 1. Scatter rectangular rooms with at least two squares of rock between
///    them, shrinking room sizes if they won't all fit.
/// 2. Join rooms with a minimum spanning tree on Manhattan distance, then add
///    one extra loop corridor per four rooms.
/// 3. Carve L-shaped corridors centre to centre and record every place a
///    corridor crosses into a room as an opening.
/// 4. Pick the entrance (the room nearest the bottom edge) and the ending room
///    (deepest by corridor hops, biggest on a tie), and number the rest by
///    depth.
/// 5. Choose door types, room kinds for the danger, traps and stairs.
class LayoutGenerator {
  const LayoutGenerator();

  DungeonLayout generate({
    required int width,
    required int height,
    required int rooms,
    required int seed,
    required Danger danger,
  }) {
    final requested = math.max(1, rooms);
    final r = Mulberry32(seed);

    // 1. Rooms.
    var maxD = math.max(
        3, math.min(8, math.sqrt(width * height * 0.42 / requested).round()));
    var boxes = <_Box>[];
    for (var pass = 0; pass < 6; pass++) {
      boxes = <_Box>[];
      for (var t = 0; t < 900 && boxes.length < requested; t++) {
        final w = r.nextInt(3, maxD);
        final h = r.nextInt(3, maxD);
        if (w > width - 2 || h > height - 2) continue;
        final x = r.nextInt(1, width - w - 1);
        final y = r.nextInt(1, height - h - 1);
        var ok = true;
        for (final o in boxes) {
          if (x < o.x + o.w + 2 &&
              o.x < x + w + 2 &&
              y < o.y + o.h + 2 &&
              o.y < y + h + 2) {
            ok = false;
            break;
          }
        }
        if (ok) boxes.add(_Box(x, y, w, h));
      }
      if (boxes.length >= requested) break;
      maxD = math.max(3, maxD - 1);
    }
    final n = boxes.length;

    int dist(_Box a, _Box b) => (a.cx - b.cx).abs() + (a.cy - b.cy).abs();

    // 2. Minimum spanning tree, then loops.
    final edges = <_Edge>[];
    final used = <int>{0};
    final inTree = <int>[0];
    while (inTree.length < n) {
      _Candidate? best;
      for (final i in inTree) {
        for (var j = 0; j < n; j++) {
          if (used.contains(j)) continue;
          final d = dist(boxes[i], boxes[j]);
          if (best == null || d < best.d) best = _Candidate(i, j, d, 0);
        }
      }
      final pick = best!;
      used.add(pick.b);
      inTree.add(pick.b);
      edges.add(_Edge(pick.a, pick.b, false));
    }
    final candidates = <_Candidate>[];
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final linked = edges
            .any((e) => (e.a == i && e.b == j) || (e.a == j && e.b == i));
        if (!linked) {
          candidates
              .add(_Candidate(i, j, dist(boxes[i], boxes[j]), candidates.length));
        }
      }
    }
    // Stable by distance: ties keep their original order.
    candidates.sort((p, q) {
      final c = p.d.compareTo(q.d);
      return c != 0 ? c : p.order.compareTo(q.order);
    });
    for (var k = 0; k < n ~/ 4 && candidates.isNotEmpty; k++) {
      final pick = math.min(3, candidates.length);
      final c = candidates.removeAt((r.next() * pick).floor());
      edges.add(_Edge(c.a, c.b, true));
    }

    // 3. Carve.
    final grid = List<List<int>>.generate(
        height, (_) => List<int>.filled(width, DungeonLayout.rockCell));
    for (var i = 0; i < n; i++) {
      final o = boxes[i];
      for (var y = o.y; y < o.y + o.h; y++) {
        for (var x = o.x; x < o.x + o.w; x++) {
          grid[y][x] = i;
        }
      }
    }
    final open = <String, _Open>{};
    for (final e in edges) {
      final a = boxes[e.a];
      final b = boxes[e.b];
      var x = a.cx;
      var y = a.cy;
      final path = <GridPoint>[GridPoint(x, y)];
      void go(int tx, int ty) {
        while (x != tx) {
          x += x < tx ? 1 : -1;
          path.add(GridPoint(x, y));
        }
        while (y != ty) {
          y += y < ty ? 1 : -1;
          path.add(GridPoint(x, y));
        }
      }

      if (r.next() < 0.5) {
        go(b.cx, a.cy);
        go(b.cx, b.cy);
      } else {
        go(a.cx, b.cy);
        go(b.cx, b.cy);
      }
      for (final p in path) {
        if (grid[p.y][p.x] == DungeonLayout.rockCell) {
          grid[p.y][p.x] = DungeonLayout.corridorCell;
        }
      }
      for (var p = 1; p < path.length; p++) {
        final pa = path[p - 1];
        final pb = path[p];
        final ga = grid[pa.y][pa.x];
        final gb = grid[pb.y][pb.x];
        if (ga == gb) continue;
        final vertical = pa.y == pb.y;
        final ex = vertical ? math.max(pa.x, pb.x) : pa.x;
        final ey = vertical ? pa.y : math.max(pa.y, pb.y);
        open.putIfAbsent(Opening.edgeKey(ex, ey, vertical),
            () => _Open(ex, ey, vertical, gb >= 0 ? gb : ga, e.extra));
      }
    }

    // 4. Entrance, ending room, numbers.
    final adj = List<List<int>>.generate(n, (_) => <int>[]);
    for (final e in edges) {
      adj[e.a].add(e.b);
      adj[e.b].add(e.a);
    }
    var ent = 0;
    for (var i = 0; i < n; i++) {
      final o = boxes[i];
      final cur = boxes[ent];
      if (o.cy > cur.cy || (o.cy == cur.cy && o.cx < cur.cx)) ent = i;
    }
    final depth = List<int>.filled(n, -1);
    final queue = <int>[];
    if (n > 0) {
      depth[ent] = 0;
      queue.add(ent);
    }
    for (var qi = 0; qi < queue.length; qi++) {
      final u = queue[qi];
      for (final v in adj[u]) {
        if (depth[v] < 0) {
          depth[v] = depth[u] + 1;
          queue.add(v);
        }
      }
    }
    var end = ent;
    for (var i = 0; i < n; i++) {
      if (i == ent) continue;
      final o = boxes[i];
      final cur = boxes[end];
      final ar = o.w * o.h;
      final ae = cur.w * cur.h;
      if (end == ent ||
          depth[i] > depth[end] ||
          (depth[i] == depth[end] &&
              (ar > ae ||
                  (ar == ae &&
                      dist(o, boxes[ent]) > dist(cur, boxes[ent]))))) {
        end = i;
      }
    }
    final rest = <int>[
      for (var i = 0; i < n; i++)
        if (i != ent && i != end) i,
    ];
    rest.sort((a, b) {
      var c = depth[a] - depth[b];
      if (c != 0) return c;
      c = boxes[b].cy - boxes[a].cy;
      if (c != 0) return c;
      return boxes[a].cx - boxes[b].cx;
    });
    final number = List<int>.filled(n, 0);
    if (n > 0) number[ent] = 1;
    for (var k = 0; k < rest.length; k++) {
      number[rest[k]] = k + 2;
    }
    if (end != ent) number[end] = n;

    // 5. Doors, kinds, traps, stairs.
    var lockedDone = false;
    final keys = open.keys.toList()..sort();
    for (final k in keys) {
      final o = open[k]!;
      if (o.room == end && !o.extra && !lockedDone) {
        o.type = DoorType.locked;
        lockedDone = true;
      } else if (o.extra && r.next() < 0.5) {
        o.type = DoorType.secret;
      } else {
        o.type = r.next() < 0.6 ? DoorType.door : DoorType.arch;
      }
    }

    final r2 = Mulberry32((seed ^ 0x51ED) & 0xFFFFFFFF);
    final pool = _kindPools[danger]!;
    final kinds = <RoomKind>[];
    for (var i = 0; i < n; i++) {
      if (i == ent) {
        kinds.add(RoomKind.entrance);
      } else if (i == end) {
        kinds.add(RoomKind.end);
      } else {
        kinds.add(pool[(r2.next() * pool.length).floor()]);
      }
    }

    final corridorCells = <GridPoint>[];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (grid[y][x] == DungeonLayout.corridorCell) {
          corridorCells.add(GridPoint(x, y));
        }
      }
    }
    final trapCount = danger == Danger.traps
        ? 3 + n ~/ 3
        : (danger == Danger.mixed ? 2 : 1);
    final traps = <GridPoint>[];
    for (var t = 0; t < trapCount && corridorCells.isNotEmpty; t++) {
      traps.add(
          corridorCells.removeAt((r2.next() * corridorCells.length).floor()));
    }
    for (var i = 0; i < n; i++) {
      if (kinds[i] == RoomKind.trap) {
        final o = boxes[i];
        traps.add(GridPoint(o.x + (r2.next() * o.w).floor(), o.y + o.h - 1));
      }
    }

    final roomList = <Room>[
      for (var i = 0; i < n; i++)
        Room(
          index: i,
          number: number[i],
          x: boxes[i].x,
          y: boxes[i].y,
          width: boxes[i].w,
          height: boxes[i].h,
          kind: kinds[i],
        ),
    ];
    final entBox = n > 0 ? boxes[ent] : null;
    return DungeonLayout(
      width: width,
      height: height,
      rooms: roomList,
      grid: grid,
      openings: {
        for (final o in open.values)
          Opening.edgeKey(o.x, o.y, o.vertical): Opening(
            x: o.x,
            y: o.y,
            vertical: o.vertical,
            roomIndex: o.room,
            onLoop: o.extra,
            type: o.type,
          ),
      },
      stairs: entBox == null
          ? const GridPoint(0, 0)
          : GridPoint(entBox.cx, entBox.y + entBox.h - 1),
      traps: traps,
      requestedRooms: requested,
    );
  }

  static const Map<Danger, List<RoomKind>> _kindPools = {
    Danger.puzzle: [
      RoomKind.puzzle,
      RoomKind.puzzle,
      RoomKind.empty,
      RoomKind.treasure,
      RoomKind.combat,
    ],
    Danger.traps: [
      RoomKind.trap,
      RoomKind.trap,
      RoomKind.empty,
      RoomKind.treasure,
      RoomKind.combat,
    ],
    Danger.horde: [
      RoomKind.combat,
      RoomKind.combat,
      RoomKind.combat,
      RoomKind.empty,
      RoomKind.treasure,
    ],
    Danger.elite: [
      RoomKind.elite,
      RoomKind.empty,
      RoomKind.empty,
      RoomKind.treasure,
    ],
    Danger.mixed: [
      RoomKind.combat,
      RoomKind.trap,
      RoomKind.puzzle,
      RoomKind.empty,
      RoomKind.treasure,
    ],
  };
}

class _Box {
  _Box(this.x, this.y, this.w, this.h);

  final int x;
  final int y;
  final int w;
  final int h;

  int get cx => x + w ~/ 2;
  int get cy => y + h ~/ 2;
}

class _Edge {
  _Edge(this.a, this.b, this.extra);

  final int a;
  final int b;
  final bool extra;
}

class _Candidate {
  _Candidate(this.a, this.b, this.d, this.order);

  final int a;
  final int b;
  final int d;
  final int order;
}

class _Open {
  _Open(this.x, this.y, this.vertical, this.room, this.extra);

  final int x;
  final int y;
  final bool vertical;
  final int room;
  final bool extra;
  DoorType type = DoorType.arch;
}
