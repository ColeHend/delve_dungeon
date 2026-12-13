import 'dart:ui' as ui;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// renderDungeonMapPng: image size, view and palette differences, pixels.

final _generator = DungeonGenerator();

Dungeon _dungeon({int width = 25, int height = 25}) => _generator.generate(
    DungeonParams(gridWidth: width, gridHeight: height, danger: Danger.mixed));

/// Width and height from the PNG's IHDR chunk (bytes 16..23, big-endian).
(int, int) _pngSize(Uint8List png) {
  expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10],
      reason: 'PNG signature');
  expect(String.fromCharCodes(png.sublist(12, 16)), 'IHDR');
  final data = ByteData.sublistView(png);
  return (data.getUint32(16), data.getUint32(20));
}

/// Decodes [png] to straight RGBA bytes and its width.
Future<(Uint8List, int)> _pixels(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final width = image.width;
  image.dispose();
  codec.dispose();
  return (data!.buffer.asUint8List(), width);
}

/// The 0xRRGGBB at pixel ([x], [y]).
int _rgbAt((Uint8List, int) pixels, int x, int y) {
  final (bytes, width) = pixels;
  final i = (y * width + x) * 4;
  return bytes[i] << 16 | bytes[i + 1] << 8 | bytes[i + 2];
}

int _rgb(ui.Color c) => c.toARGB32() & 0xFFFFFF;

void main() {
  setUpAll(loadBundledFonts);

  for (final (w, h) in [(25, 25), (40, 20)]) {
    for (final cell in [24.0, 12.0]) {
      testWidgets('a ${w}x$h grid at cell $cell is W*cell*2 by H*cell*2',
          (tester) async {
        final d = _dungeon(width: w, height: h);
        final png = await tester.runAsync(() => renderDungeonMapPng(
              layout: d.layout,
              palette: MapPalette.classicBlue,
              view: MapView.dm,
              loot: d.loot,
              cellSize: cell,
            ));
        expect(
            _pngSize(png!), ((w * cell * 2).round(), (h * cell * 2).round()));
      });
    }
  }

  testWidgets('pixelRatio scales the image', (tester) async {
    final d = _dungeon();
    final png = await tester.runAsync(() => renderDungeonMapPng(
          layout: d.layout,
          palette: MapPalette.classicBlue,
          view: MapView.players,
          pixelRatio: 1,
        ));
    expect(_pngSize(png!), (600, 600));
  });

  testWidgets('the DM image differs from the Players image', (tester) async {
    final d = _dungeon();
    final images = await tester.runAsync(() async => [
          for (final view in MapView.values)
            await renderDungeonMapPng(
              layout: d.layout,
              palette: MapPalette.classicBlue,
              view: view,
              loot: d.loot,
            ),
        ]);
    expect(listEquals(images![0], images[1]), isFalse);
  });

  testWidgets('each palette gives a different image', (tester) async {
    final d = _dungeon();
    final images = await tester.runAsync(() async => [
          for (final palette in MapPalette.all)
            await renderDungeonMapPng(
              layout: d.layout,
              palette: palette,
              view: MapView.players,
            ),
        ]);
    for (var i = 0; i < images!.length; i++) {
      for (var j = i + 1; j < images.length; j++) {
        expect(listEquals(images[i], images[j]), isFalse,
            reason: '${MapPalette.all[i].name} vs ${MapPalette.all[j].name}');
      }
    }
  });

  testWidgets('the same input renders the same bytes', (tester) async {
    final d = _dungeon();
    Future<Uint8List> render() => renderDungeonMapPng(
        layout: d.layout, palette: MapPalette.night, view: MapView.dm);
    final pair =
        await tester.runAsync(() async => [await render(), await render()]);
    expect(listEquals(pair![0], pair[1]), isTrue);
  });

  for (final palette in MapPalette.all) {
    testWidgets(
        '${palette.name}: room floor is paper, the corner is rock '
        '(rim clipped)', (tester) async {
      final d = _dungeon();
      const cell = 24.0;
      const ratio = 2.0;
      final pixels = await tester.runAsync(() async => _pixels(
          await renderDungeonMapPng(
              layout: d.layout,
              palette: palette,
              view: MapView.players,
              cellSize: cell,
              pixelRatio: ratio)));

      // The middle of each room's top-left square: inside the walls, clear
      // of the number pill at the room's centre and of doors on the edges.
      // The Players view has no loot or traps; skip the stairs square.
      var checked = 0;
      for (final room in d.layout.rooms) {
        if (room.x == d.layout.stairs!.x && room.y == d.layout.stairs!.y) {
          continue;
        }
        final px = ((room.x + 0.5) * cell * ratio).round();
        final py = ((room.y + 0.5) * cell * ratio).round();
        expect(_rgbAt(pixels!, px, py), _rgb(palette.paper),
            reason: 'room ${room.number}');
        checked++;
      }
      expect(checked, greaterThan(3));

      // The 2 px wall rim lies outside the map, so the image starts with
      // the outer rock.
      expect(_rgbAt(pixels!, 0, 0), _rgb(palette.rock));
      expect(_rgbAt(pixels, 0, 0), isNot(_rgb(palette.wall)));
      final w = (d.layout.width * cell * ratio).round();
      final h = (d.layout.height * cell * ratio).round();
      expect(_rgbAt(pixels, w - 4, 2), _rgb(palette.rock));
      expect(_rgbAt(pixels, 2, h - 4), _rgb(palette.rock));
    });
  }

  testWidgets('a selected room is drawn on the selected floor colour',
      (tester) async {
    final d = _dungeon();
    final room = d.layout.rooms.firstWhere(
        (r) => !(r.x == d.layout.stairs!.x && r.y == d.layout.stairs!.y));
    final pixels = await tester.runAsync(() async => _pixels(
        await renderDungeonMapPng(
            layout: d.layout,
            palette: MapPalette.classicBlue,
            view: MapView.players,
            selectedRoom: room.number)));
    // The middle of the top-left square: inside the selection outline
    // (drawn just outside the room) and clear of the number pill.
    final px = ((room.x + 0.5) * 48).round();
    final py = ((room.y + 0.5) * 48).round();
    expect(_rgbAt(pixels!, px, py), _rgb(MapPalette.classicBlue.selectedFloor));
  });

  testWidgets('the skull follows bossRoomNumber and stays off other floors',
      (tester) async {
    final d = _generator.generate(const DungeonParams(floors: 2));
    final boss = d.finalRoom!;
    expect(d.floorOf(boss.number), 1);
    final top = d.floors[0];
    final bottom = d.floors[1];
    final loot = d.loot;

    // Pixel ratio 1 at cell 24: one pixel per logical pixel.
    Future<(Uint8List, int)> draw(DungeonLayout layout,
            {bool showBossMarker = true, int? bossRoomNumber}) async =>
        (await tester.runAsync(() async => _pixels(await renderDungeonMapPng(
              layout: layout,
              palette: MapPalette.classicBlue,
              view: MapView.dm,
              loot: loot,
              showBossMarker: showBossMarker,
              bossRoomNumber: bossRoomNumber,
              pixelRatio: 1,
            ))))!;

    /// The pixels where [a] and [b] differ, as (x, y).
    List<(int, int)> diff((Uint8List, int) a, (Uint8List, int) b) {
      final (ab, w) = a;
      final (bb, _) = b;
      expect(ab.length, bb.length);
      return [
        for (var i = 0; i < ab.length; i += 4)
          if (ab[i] != bb[i] ||
              ab[i + 1] != bb[i + 1] ||
              ab[i + 2] != bb[i + 2])
            ((i ~/ 4) % w, (i ~/ 4) ~/ w),
      ];
    }

    /// Every pixel of [d] lies in the 14 px skull box of [room], with a
    /// pixel of slack for the stroke.
    void inSkullBox(List<(int, int)> d, Room room) {
      final left = (room.x + room.width / 2) * 24 - 7;
      final topY = (room.y + room.height / 2) * 24 + 11;
      for (final (x, y) in d) {
        expect(x, inInclusiveRange(left - 2, left + 16), reason: '($x, $y)');
        expect(y, inInclusiveRange(topY - 2, topY + 16), reason: '($x, $y)');
      }
    }

    // Floor 0: the boss room is on floor 1, so no skull either way. With
    // no number the fallback finds none either, as the floor has stairs down.
    expect(top.stairsDown, isNotNull);
    final topPlain = await draw(top, showBossMarker: false);
    expect(
        diff(await draw(top, bossRoomNumber: boss.number), topPlain), isEmpty);
    expect(diff(await draw(top), topPlain), isEmpty);

    // A number on this floor is honoured: the stairs-down room gets it.
    final descent = top.descentRoom!;
    final onDescent =
        diff(await draw(top, bossRoomNumber: descent.number), topPlain);
    expect(onDescent, isNotEmpty);
    inSkullBox(onDescent, descent);

    // Floor 1: the skull sits in the final room.
    final bottomPlain = await draw(bottom, showBossMarker: false);
    final onBoss =
        diff(await draw(bottom, bossRoomNumber: boss.number), bottomPlain);
    expect(onBoss, isNotEmpty);
    inSkullBox(onBoss, boss);
  });

  test('a non-positive cell size or pixel ratio is an error', () {
    final d = _dungeon();
    expect(
        () => renderDungeonMapPng(
            layout: d.layout,
            palette: MapPalette.classicBlue,
            view: MapView.dm,
            cellSize: 0),
        throwsArgumentError);
    expect(
        () => renderDungeonMapPng(
            layout: d.layout,
            palette: MapPalette.classicBlue,
            view: MapView.dm,
            pixelRatio: -1),
        throwsArgumentError);
  });
}
