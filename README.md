# delve_dungeon

Delve: seeded dungeon generation, your loot rules, the map painter and the
widget kit from the design, plus the app built from them (phone flow, desktop
editor, House rules page).

```
lib/
  delve_dungeon.dart            exports everything below
  src/core/                     pure Dart, no Flutter imports
    rng.dart                    Mulberry32 seeded random numbers
    models.dart                 sizes, dangers, rarities, rooms, doors, layout, walls
    house_rules.dart            every number the generator uses: JSON save/load,
                                editing helpers, validate()
    layout_generator.dart       rooms, corridors, doors, traps, stairs, numbering
    loot_calculator.dart        loot score, rarity cap, item spread, gold
    names.dart                  "Undercroft of the Weeping Bell"
    dungeon_generator.dart      DungeonParams, Dungeon, DungeonGenerator, helpers
    layout_edit.dart            hand edits: EditOp types, applyEdit, refusals
    map_check.dart              soft warnings on a map (unreachable rooms, stairs)
    map_selection.dart          what is selected: a room, door, trap or stairs
    share_code.dart             share codes: DELVE1 (settings + rules) and
                                DELVE2 (floors, edited maps)
    rules_explain.dart          the step-by-step loot explanation (Check a dungeon)
  src/ui/
    delve_theme.dart            colors, radii, shadows, type, DelveDensity, ThemeData
    delve_icons.dart            the design's icons as painted paths
    dungeon_map.dart            DungeonMap widget + DungeonMapPainter
    map_editor.dart             DungeonMapEditor: the tools on the map (mouse, touch)
    map_hit_test.dart           which square, room, wall, trap or stairs a point hits
    map_glyphs.dart, map_legend.dart, map_frame.dart
                                glyphs, legend, desktop map well, phone viewport, zoom
    map_image.dart              renderDungeonMapPng (map export)
    rarity_widgets.dart, loot_panel.dart, room_detail.dart
                                rarity ladder and tags, loot panel, room detail
    controls/                   segmented, size picker, stepper, pill, switch,
                                buttons, tool palette, sheet, callout, seed chip...
test/                           pins the design prototype's outputs, kit and map tests
example/lib/                    the Delve app (the thing you run)
  main.dart                     loads saved prefs and dungeons, picks phone or desktop layout
  app/                          DungeonSession (state, undo), saved dungeons and autosave,
                                prefs, export, shell
  landing/                      landing screen: New dungeon, Open share code, saved list
  phone/                        New dungeon, Map, Room and Loot sheets, More menu
  desktop/                      editor: top bar, generator panel, map pane, inspector
  rules/                        House rules page and its Check a dungeon panel
tool/package.sh                 builds the APK and Linux zip into dist/
```

## The app

The app opens on a **landing screen**: New dungeon, Open share code and the
list of your saved dungeons (a grid of cards on desktop, rows on the phone),
each with a map thumbnail, its size, rooms and CR, and when it was last
edited. The ⋯ button on an entry offers Rename, Duplicate and Delete; tap the card to open it.
House rules is also reachable from here. Everything after that is one app,
two layouts, picked by window size:

- **Phone** (narrower than 840 dp, or shorter than 500 dp, so a phone in
  landscape too): New dungeon form with a live loot preview, then the map.
  Tap a room for the Room sheet (purpose, loot, doors, DM notes); tap the
  Loot bar for the Loot sheet. Swipe a sheet down or press Back to close it.
  The ⋯ menu copies the seed or a share code, shares the map image (this
  floor or all floors), switches the map style and coordinates, opens House
  rules and goes back to All dungeons.
- **Desktop** (840 dp and wider): the editor. Generator panel, map and
  inspector in three columns that scroll on their own from 1280 dp; below
  that, the map and inspector stack to the right of the panel. Changes apply
  live. Undo and redo with Ctrl+Z and Ctrl+Shift+Z (or Ctrl+Y). Export copies
  a share code, saves the map as a PNG, or with several floors saves all
  floors in one image.
- **House rules** (top bar tab on desktop, link on the landing screen and the
  phone form): every range, cap, modifier, rarity spread and item pool the
  generator uses, with a Check a dungeon panel that explains the loot step by
  step.

**Floors.** A dungeon has 1 to 5 floors (the Floors stepper in the generator
panel and on the phone's New dungeon form). Rooms is per floor, so 3 floors × 8 rooms is 24 rooms, and
room numbers run on from floor to floor. Each floor's stairs down line up
with the stairs up on the floor below. Switch floors with the floor tabs
above the desktop map, or on the phone with the floor chip, whose Floors
sheet also adds a floor below or removes the last one.

**Hand editing.** Every map can be reshaped by hand, or started empty:
Blank map on the desktop landing screen, "Start with a blank map" on the
phone's New dungeon form.

- *Desktop:* the tool palette in the top bar, with hotkeys while the map has
  focus: V Select, R Draw room, C Draw corridor, D Place door, T Place trap,
  S Place stairs, E Erase. Drag to draw a room or a corridor; with Select,
  drag a room to move it or its handles to resize it. The inspector's room
  card has an Edit room section (kind, width and height, column and row,
  Delete room); arrows nudge the selected room and Shift+arrows resize it.
  A door, trap or stairs opens its own card (door type, Remove, Go to floor
  N). The Rooms tab, grouped by floor, has Add room and Renumber rooms. Map
  check warnings (an unreachable room, no entrance, missing stairs) sit in
  the generator panel.
- *Phone:* the tool dock (under the map; beside it in landscape). With a
  drawing tool, one finger draws and two fingers pan and zoom; the edit bar
  shows the tool's hint, Undo, Redo and Done. A tapped room's sheet has an
  Edit room section, and a tapped door, trap or stairs shows a selection
  bar. The ⋯ menu adds Add room (a 3×3 room without a drag), Renumber
  rooms and, on an edited map, Grid size (applied when you tap Apply, never
  cropping the drawing). Back clears a selection first, then returns to
  Select, then leaves the map.

Editing happens in the DM view: the Players view only selects, and shows
no traps or secret doors.

Each edit is one undo step, and changing the map's settings later follows
simple rules: CR and modifiers only touch the loot; Generate, a new seed,
Rooms or Size make a new generated map (the edits come back with Undo).

**Autosave.** Each dungeon is one saved entry, created as soon as there is something to
keep (desktop New, Generate on the phone form, a pasted code) and updated as you work, like a document. Saving happens a moment after each
change, and anything pending is flushed when the app is paused or closed. An
entry keeps the settings and seed, the house rules it was built
with, its floors and every map edit, your DM notes, room purposes, the map
style and its title (rename it
from the landing screen; leave it empty for the generated name). Opening an
entry restores those, even if your rules have changed since. Undo history
starts fresh each time you open it.

**House rules apply to new dungeons only.** Saved rules are what New dungeon
and pasted seeds use; the dungeon you have open keeps the rules it was made
with, and the page says so. "Generate with these rules" starts a new entry
rather than changing the open one. Pasting a share code opens it as a new
entry too; it never overwrites the open dungeon.

**Undo for cleared work.** A change that throws work away says so in a
snackbar with Undo (Ctrl+Z does the same on desktop), which brings back the
map and the notes:

- "DM notes cleared": a new map in place (Generate, the dice, or changing
  rooms, size or grid) clears the notes and room purposes, since they
  belong to the old rooms;
- "Map edits cleared" (or "Map edits and DM notes cleared"): a new map in
  place of a hand-edited one (Generate, the dice, or changing rooms or
  size; a grid change there resizes the canvas and keeps the edits);
- "Floor 3 removed": fewer floors took a floor with rooms or notes;
- "Room 4 and its notes deleted": a deleted room had notes.

**Share codes.** Copy share code gives a `DELVE1.` code for an unedited
one-floor dungeon (the same code as before floors existed) and a `DELVE2.`
code for several floors (settings only, about as short) or for an edited
map, whose longer code carries the map itself ("includes your map edits"). Older versions of the app can't open
`DELVE2.` codes.

**Screen readers.** Each edit is read out ("Room 9 added", "Door: locked",
"Corridor drawn, 6 squares"), and a refused one says why.

**Ways back to the list.** From the phone form: the system back button, or Close on a new
dungeon before Generate (on an existing dungeon's settings form Close goes
back to the map). From the phone map: More > All dungeons (the back arrow still goes to
the form). On desktop: the Dungeons tab in the top bar.

The app adds three packages to the library's own: `shared_preferences` (the
map style and house rules defaults, plus each saved dungeon as its own entry
and a list of them), `file_selector` (the Linux save dialog for the map PNG)
and `share_plus` (the Android share sheet for it).

## Run and build the app

The app you can run is in `example/`. Everything below runs on Linux.

### Prerequisites

- Flutter stable, 3.16 or newer (tested on 3.50.3). Run `flutter doctor` to see
  what's missing.
- For the Linux desktop app (Ubuntu/Debian package names):

  ```
  sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev
  flutter config --enable-linux-desktop
  ```

- For Android: the Android SDK (platform 36, NDK 28.2.13676358) and JDK 17+.
  The first build also downloads Gradle, the Android Gradle plugin and Kotlin.

### Run it

```
cd example
flutter pub get
flutter run -d linux                 # opens a desktop window
```

On a phone or emulator:

```
flutter devices                      # phone plugged in with USB debugging on
flutter emulators                    # or list your emulators...
flutter emulators --launch <id>      # ...and start one
flutter run -d <device id>
```

While it runs, press `r` to hot reload after a code change and `q` to quit.

### Make the APK and Linux zip

From the repo root:

```
tool/package.sh            # both
tool/package.sh apk        # APK only
tool/package.sh linux      # Linux zip only
```

It builds release versions and puts them in `dist/`:

| File | What it is |
| --- | --- |
| `dist/Delve-0.1.0.apk` | Installs on any Android phone (about 75 MB) |
| `dist/Delve-0.1.0-linux-x64.zip` | A `Delve` folder to unzip and run on a Linux desktop |

The script runs `flutter build` for you. To run those builds yourself:

```
cd example
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
flutter build linux --release    # build/linux/x64/release/bundle/delve
```

Release Android builds skip lint (`checkReleaseBuilds = false` in
`example/android/app/build.gradle.kts`): under AGP 9.3, lint crashes on a
plugin's Java sources now and then and fails the build. Run
`./gradlew lint` in `example/android` to lint on purpose.

### Install the APK on your phone

With a USB cable: turn on Developer options and USB debugging on the phone,
plug it in, then

```
adb install -r dist/Delve-0.1.0.apk
```

Without a cable: copy the APK to the phone (Google Drive, email it to
yourself, or USB file transfer), open it from the Files app, and allow
"Install unknown apps" for that app when asked. If Play Protect warns about
an unknown developer, tap "Install anyway". Delve shows up in the app drawer.

To update, install the new APK over the old one. Release builds are signed
with this computer's Android debug key (`~/.android/debug.keystore`), so an
APK built here installs over one built here. An APK built on another
computer has a different key: uninstall the old app first. A debug key is
fine for sideloading; to publish on the Play Store, set up a real key
(https://docs.flutter.dev/deployment/android#sign-the-app).

For a smaller APK, `flutter build apk --release --split-per-abi` makes one
file per phone CPU type; modern phones want `app-arm64-v8a-release.apk`.

### Share the Linux zip

Send `dist/Delve-0.1.0-linux-x64.zip`. The person unzips it, opens the
`Delve` folder and runs `delve` (double-click, or `./delve` in a terminal).
It needs a 64-bit Linux desktop with GTK 3, which Ubuntu, Mint, Fedora and
Debian desktops already have, and no internet. A `README.txt` inside the zip
tells them the same thing.

The zip is Linux only. Flutter builds Windows apps only on Windows and Mac
apps only on a Mac.

### Release a new version

Bump `version:` in `example/pubspec.yaml`, both halves (for example `0.1.0+1`
to `0.1.1+2`; the number after `+` must go up for Android), then run
`tool/package.sh` again. The file names in `dist/` follow the version.

## Use it

Add it to your app as a path dependency:

```yaml
dependencies:
  delve_dungeon:
    path: ../delve_dungeon
```

```dart
final generator = DungeonGenerator(); // HouseRules.defaults()
var dungeon = generator.generate(const DungeonParams(
  cr: 4,
  size: DungeonSize.medium,
  rooms: 5,
  danger: Danger.mixed,
  boss: false,
  seed: 2237996292,
));

dungeon.name;              // Cisterns of the Weeping Bell
dungeon.loot.score;        // 9
dungeon.loot.topRarity;    // Rarity.uncommon
dungeon.loot.items;        // +1 Weapon in room 5, three commons
formatGp(dungeon.loot.gold); // 500 gp

// Settings that don't move rooms (CR, modifiers) keep the map:
dungeon = generator.withParams(dungeon, dungeon.params.copyWith(cr: 5));
// New items, same map:
dungeon = generator.rerollLoot(dungeon);
// Brand new dungeon:
dungeon = generator.generate(
    dungeon.params.copyWith(seed: DungeonGenerator.randomSeed(), lootNonce: 0));
// Several floors (1..5); rooms and size are per floor, numbers run on:
dungeon = generator.generate(dungeon.params.copyWith(floors: 3));
dungeon.floors;             // three DungeonLayouts, stairs lined up
dungeon.finalRoom;          // the ending room on the deepest floor
dungeon.roomByNumber(12);   // (floor: 1, room: Room(12, ...))
```

Draw it:

```dart
DungeonMap(
  layout: dungeon.layout,
  cellSize: 24,                       // px per 5 ft square
  palette: MapPalette.classicBlue,    // or parchment, night
  view: MapView.dm,                   // players hides traps, loot, secret doors
  loot: dungeon.loot.items,
  showBossMarker: dungeon.params.showsBossMarker,
  bossRoomNumber: dungeon.finalRoom?.number, // skull only on its floor
  showCoordinates: true,              // A–Y across, 1–25 down
  selectedRoom: selected,
  onRoomTap: (room) => setState(() => selected = room.number),
)
```

Wrap it in an `InteractiveViewer` for pinch zoom on phones, or use the kit's
`PhoneMapViewport` (phone) and `MapWell` (desktop) from the design.

Share a dungeon as text: `ShareCode.encode(params, rules)` gives a
`DELVE1.…` code (`DELVE2.…` for several floors) and `ShareCode.parse(text)`
reads it back (or a bare seed), never throwing on bad input.

Edit a map by hand with `applyEdit(dungeon, floor, op)`, where `op` is one
of the `EditOp` types (`AddRoom`, `MoveRoom`, `PaintCorridor`, `SetOpening`,
`AddFloor`, `Renumber` and more). It returns `EditRefused(reason)` or an
`EditApplied` to rebuild with
`DungeonGenerator().build(result.params, floors: result.floors)`. Loot stays
in the same rooms unless rooms or floors come or go, or a room becomes the
entrance or the ending room. `checkMap`
lists soft warnings (unreachable rooms, missing stairs), and
`ShareCode.encode(params, rules, floors: dungeon.floors)` carries the edited
map in a `DELVE2.…` code.

## Same seed, same dungeon as the design

The RNG and every generation step follow the JavaScript prototype in the
design's desktop editor, call for call. A seed builds the same rooms, doors,
traps and loot in both. `DungeonParams()` defaults to the editor's opening
dungeon (seed `77FB·FDAE`). The RNG does its 32-bit math in 16-bit halves,
so it stays exact on Flutter web too.

Same seed and settings, same *generated* dungeon. A hand-edited map is no
longer what the seed builds, so it travels whole in its `DELVE2.` share code
and saved entry instead.

Changing `HouseRules` (pool sizes, ranges) changes the loot a seed rolls, so
save the rules alongside any seed you share.

## Rule readings

Where the brief left room, the code does this:

- Medium rolls 3–5 items, so your Medium CR 4 example gets 1 Uncommon plus
  2–4 Commons rather than exactly 1 Common.
- Dead end removes the top prize (one fewer item) and multiplies gold. The
  other items keep their rarities.
- Boss and No combat can't both apply. No combat only counts for Puzzle and
  Traps.
- The loot score counts rooms that actually fit on the grid.
  `layout.crowded` tells you when some didn't, and `suggestedGridSize` gives
  a grid to offer instead.

Each of these is one place in `loot_calculator.dart` or `DungeonParams`.

## Tests

```
flutter test                    # package: parity suites, kit, map, theme/fonts, share codes
cd example && flutter test      # the app: phone, desktop and House rules flows,
                                # accessibility (semantics, text scale, keyboard), goldens
```

Golden tests (screens compared against PNGs in `test/goldens/`) are tagged
`golden` and only match on Linux; elsewhere run
`flutter test --exclude-tags golden`. After a deliberate visual change,
`flutter test --update-goldens`, then look at the new PNGs before committing.

The expected values in `test/` were produced by the prototype, so a pass
means the Dart build matches the design seed for seed.

To run the same parity suites and the UI flow inside the real builds:

```
cd example
flutter test integration_test -d linux
flutter test integration_test -d <android device id>     # see `flutter devices`
```

## Fonts

Interface text uses Inter and numbers use JetBrains Mono, both through
`google_fonts`. The eight static files the package uses (Inter 400 to 700,
JetBrains Mono 400 to 700) are bundled in `assets/google_fonts/` (see the
README there), so nothing is downloaded at runtime and a release Android build
needs no INTERNET permission. Set `GoogleFonts.config.allowRuntimeFetching =
false` in your app (the example does) so a weight that is not bundled logs an
error instead of quietly going to the network.

Names and titles use the variable Fraunces font, bundled in `assets/fonts/`
and declared as the package font family `DelveFraunces` (an app sees it as
`packages/delve_dungeon/DelveFraunces`). `DelveText.display` sets its axes the
way the design does: `SOFT` 100, `wght` from the weight, and `opsz` equal to the
font size, which browsers apply on their own and Flutter does not.

Tests load every font up front with `test/support/fonts.dart`: the
`google_fonts` styles from the bundled files and the variable Fraunces through a
`FontLoader`. It works from the package root and from `example/`.
