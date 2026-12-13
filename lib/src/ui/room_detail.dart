import 'package:flutter/material.dart';

import '../core/dungeon_generator.dart';
import '../core/loot_calculator.dart';
import '../core/models.dart';
import 'controls/focus_ring.dart';
import 'controls/icon_button.dart';
import 'controls/kit_style.dart';
import 'controls/pill.dart';
import 'delve_icons.dart';
import 'delve_theme.dart';
import 'dungeon_map.dart' show MapView;
import 'loot_panel.dart';
import 'rarity_widgets.dart';

/// Look of a [RoomBadge].
enum RoomBadgeStyle {
  /// Brass tile, #1B1408 number: the room sheet and the desktop
  /// selected-room card.
  brass,

  /// Map-paper tile (#F4F1E8) with the number in the classic blue wall
  /// colour (#163A68): the desktop Rooms list.
  paper,
}

/// A room number on a rounded square tile (Phone-Room.dc.html line 128:
/// 40 px r11 mono 18/700; Main.dc.html line 226: 34 px r9 mono 15;
/// Main.dc.html line 235: paper 28 px r8 mono 14/700).
class RoomBadge extends StatelessWidget {
  /// A tile for room [number]. The corner radius and type size follow
  /// [size] as in the artboards unless [radius] / [fontSize] are given.
  const RoomBadge({
    super.key,
    required this.number,
    this.style = RoomBadgeStyle.brass,
    this.size = 40,
    this.radius,
    this.fontSize,
  });

  final int number;
  final RoomBadgeStyle style;
  final double size;
  final double? radius;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final brass = style == RoomBadgeStyle.brass;
    final r = radius ?? (size >= 40 ? 11.0 : (size >= 34 ? 9.0 : 8.0));
    final fs = fontSize ?? (size >= 40 ? 18.0 : (size >= 34 ? 15.0 : 14.0));
    return Semantics(
      label: 'Room $number',
      excludeSemantics: true,
      // A minimum size: large text sizes grow the tile around the number.
      child: Container(
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: brass ? DelveColors.primary : MapPalette.classicBlue.paper,
          borderRadius: BorderRadius.circular(r),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            '$number',
            maxLines: 1,
            style: DelveText.mono(fs,
                weight: FontWeight.w700,
                color: brass
                    ? DelveColors.onPrimary
                    : MapPalette.classicBlue.wall),
          ),
        ),
      ),
    );
  }
}

/// A locked or secret door of a room (Phone-Room.dc.html lines 146-147):
/// 32 px, padding 0 10, r8, #182030 on #232C3D, 8 px gap, Inter 13.
/// Locked shows a 14 x 7 #9DBDEB bar, secret a mono 12/700 "S"; on the
/// desktop card, which lists every opening, a door a 14 x 7 outline and an
/// arch its two jambs.
class DoorChip extends StatelessWidget {
  /// The chip for [opening] on [room]'s wall, e.g. "Locked, south".
  const DoorChip({super.key, required this.opening, required this.room});

  final Opening opening;
  final Room room;

  /// "Locked", "Secret", "Door" or "Arch" (the desktop door card's names,
  /// Main-Edit-Details.dc.html).
  static String typeLabel(DoorType type) => switch (type) {
        DoorType.locked => 'Locked',
        DoorType.secret => 'Secret',
        DoorType.door => 'Door',
        DoorType.arch => 'Arch',
      };

  @override
  Widget build(BuildContext context) {
    final Widget glyph = switch (opening.type) {
      DoorType.locked =>
        Container(width: 14, height: 7, color: DelveColors.doorGlyph),
      DoorType.secret => Text('S',
          style: DelveText.mono(12,
              weight: FontWeight.w700, color: DelveColors.doorGlyph)),
      DoorType.door => Container(
          width: 14,
          height: 7,
          decoration: BoxDecoration(
              border: Border.all(color: DelveColors.doorGlyph, width: 2))),
      // An open doorway: its two jambs.
      DoorType.arch => const SizedBox(
          width: 14,
          height: 7,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                  width: 2,
                  height: 7,
                  child: ColoredBox(color: DelveColors.doorGlyph)),
              SizedBox(
                  width: 2,
                  height: 7,
                  child: ColoredBox(color: DelveColors.doorGlyph)),
            ],
          )),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: DelveColors.surfaceContainer,
        borderRadius: BorderRadius.circular(DelveRadii.small),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: glyph),
          const SizedBox(width: 8),
          Text('${typeLabel(opening.type)}, ${opening.sideOf(room).label}',
              style: kitInter(13)),
        ],
      ),
    );
  }
}

/// The room sheet body (Phone-Room.dc.html lines 127-149) and, with
/// [dense], the desktop inspector's selected-room card (Main.dc.html
/// lines 224-231).
///
/// Phone: number tile, Fraunces 21 title, "<kind> · W×H sq · W×H ft", a
/// close button; purpose chips; this room's loot ("Loot here"); its locked
/// and secret doors; DM notes (2 rows). Items 12 px apart. It does not
/// scroll; wrap it in a scroll view inside a fixed-height sheet.
///
/// Desktop ([dense]): a brass-bordered card with a 34 px tile, Inter
/// 15/600 title, "W×H squares · W×H ft", a "Holds …" loot sentence and
/// DM notes (3 rows). Main shows no chips or doors there.
///
/// The purpose chips appear only when [onPurposeChanged] is given.
///
/// [MapView.players] hides the loot, doors and notes.
class RoomDetail extends StatefulWidget {
  /// Details of [room] in [dungeon]. [purpose] is a session-only label
  /// override picked from the chips (it never changes the loot);
  /// [onPurposeChanged] gets the new label, or null to go back to the
  /// room's own label. [onClose] adds the "Close room" button.
  const RoomDetail({
    super.key,
    required this.dungeon,
    required this.room,
    required this.view,
    this.purpose,
    this.onPurposeChanged,
    required this.notes,
    required this.onNotesChanged,
    this.onClose,
    this.dense = false,
    this.chipBleed,
    this.floorNumber,
    this.editSection,
    this.onDoorTap,
  });

  final Dungeon dungeon;
  final Room room;
  final MapView view;
  final String? purpose;
  final ValueChanged<String?>? onPurposeChanged;
  final String notes;
  final ValueChanged<String> onNotesChanged;
  final VoidCallback? onClose;
  final bool dense;

  /// How far the chip row scrolls past the sides, to reach the sheet's
  /// edges (`margin: 0 -16px; padding: 0 16px`). Defaults to the sheet's
  /// 16 px padding (14 for [dense], the card's).
  final double? chipBleed;

  /// The room's floor, counted from 1, shown as a "Floor 2" tag beside the
  /// title (Main-Floors.dc.html) and read with the header; null on a
  /// one-floor dungeon.
  final int? floorNumber;

  /// Extra controls shown in the DM view between the loot and the notes:
  /// the desktop card's "Edit room" section (Main-Floors.dc.html).
  final Widget? editSection;

  /// When given, the room's doors are listed as buttons that call it (the
  /// keyboard path to a door's card). [dense] lists every opening on the
  /// room's walls; the phone sheet its locked and secret doors.
  final ValueChanged<Opening>? onDoorTap;

  /// Every opening on [room]'s walls, read from the floor that holds it.
  static List<Opening> roomOpenings(Dungeon dungeon, Room room) =>
      dungeon.floors[dungeon.floorOf(room.number) ?? 0].openingsFor(room);

  /// The purpose chips: on the ending room "Final vault", "Boss lair",
  /// then "Fight", "Trap", "Puzzle", "Treasure"; other rooms get the last
  /// four (Phone-Room.dc.html lines 136-141).
  static List<String> purposeOptions(Dungeon dungeon, Room room) => [
        if (room.kind == RoomKind.end) ...['Final vault', 'Boss lair'],
        'Fight',
        'Trap',
        'Puzzle',
        'Treasure',
      ];

  /// The chip matching the room's own label, if any ("Trap room" reads as
  /// Trap, "Treasure cache" as Treasure, an elite fight as Fight).
  static String? defaultPurpose(Dungeon dungeon, Room room) {
    final label = dungeon.roomLabel(room);
    if (purposeOptions(dungeon, room).contains(label)) return label;
    return switch (room.kind) {
      RoomKind.trap => 'Trap',
      RoomKind.treasure => 'Treasure',
      RoomKind.elite => 'Fight',
      _ => null,
    };
  }

  /// The locked and secret doors on [room]'s walls, read from the floor
  /// that holds it.
  static List<Opening> notableDoors(Dungeon dungeon, Room room) => [
        for (final o in dungeon.floors[dungeon.floorOf(room.number) ?? 0]
            .openingsFor(room))
          if (o.type == DoorType.locked || o.type == DoorType.secret) o,
      ];

  /// Main.dc.html's `selLoot`: "Holds +1 Weapon (Uncommon, top prize)." or
  /// "No loot placed here.".
  static String lootSentence(List<LootItem> items) => items.isEmpty
      ? 'No loot placed here.'
      : 'Holds ${items.map((it) => '${it.name} (${it.rarity.label}'
          '${it.isTopPrize ? ', top prize' : ''})').join(', ')}.';

  @override
  State<RoomDetail> createState() => _RoomDetailState();
}

class _RoomDetailState extends State<RoomDetail> {
  late final TextEditingController _notes =
      TextEditingController(text: widget.notes);
  final FocusNode _notesFocus = FocusNode(debugLabel: 'DM notes');

  @override
  void initState() {
    super.initState();
    _notesFocus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void didUpdateWidget(RoomDetail old) {
    super.didUpdateWidget(old);
    final roomChanged =
        old.room.number != widget.room.number || old.dungeon != widget.dungeon;
    if (_notes.text != widget.notes && (roomChanged || !_notesFocus.hasFocus)) {
      _notes.text = widget.notes;
    }
  }

  @override
  void dispose() {
    _notesFocus.removeListener(_onFocus);
    _notesFocus.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _pick(String chip, String? current, String? fallback) {
    final cb = widget.onPurposeChanged;
    if (cb == null) return;
    if (chip == current) {
      // Tapping the chosen chip again drops the override, so a room whose
      // own kind has no chip (Entrance, Empty / rest) can get its label back.
      if (widget.purpose != null) cb(null);
      return;
    }
    cb(chip == fallback ? null : chip);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dungeon;
    final room = widget.room;
    final dense = widget.dense;
    final dm = widget.view == MapView.dm;
    final title = widget.purpose ?? d.roomLabel(room);
    final items = d.loot.itemsInRoom(room.number);
    final doors = RoomDetail.notableDoors(d, room);
    final floor = widget.floorNumber;
    final dims = dense
        ? '${room.width}×${room.height} squares · '
            '${room.widthFt}×${room.heightFt} ft'
        : '${room.kind.label} · ${room.width}×${room.height} sq · '
            '${room.widthFt}×${room.heightFt} ft';

    final head = Row(
      children: [
        ExcludeSemantics(
            child: RoomBadge(number: room.number, size: dense ? 34 : 40)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // "Room 8, Boss lair": one header, live so opening a room
              // (or picking another) is read out while focus stays on the
              // map.
              Semantics(
                header: true,
                liveRegion: true,
                label: 'Room ${room.number}, $title'
                    '${floor == null ? '' : ', floor $floor'}',
                excludeSemantics: true,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: dense
                            ? kitInter(15, weight: FontWeight.w600)
                            : DelveText.roomTitle(),
                      ),
                    ),
                    if (floor != null) ...[
                      const SizedBox(width: 8),
                      _FloorTag(floor),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(dims, style: DelveText.mono(12, color: DelveColors.muted)),
            ],
          ),
        ),
        if (widget.onClose != null) ...[
          const SizedBox(width: 12),
          DelveIconButton(
            icon: const DelveIcon(DelveIcons.close),
            tooltip: 'Close room',
            size:
                dense ? DelveIconButtonSize.toolbar : DelveIconButtonSize.phone,
            onPressed: widget.onClose,
          ),
        ],
      ],
    );

    final children = <Widget>[head];
    if (widget.onPurposeChanged != null) children.add(_chips(title));
    if (dm) {
      if (dense) {
        children.add(Text(RoomDetail.lootSentence(items),
            style: kitInter(12.5,
                height: 1.45, color: DelveColors.onSurfaceVariant)));
        final onDoorTap = widget.onDoorTap;
        final openings = RoomDetail.roomOpenings(d, room);
        if (onDoorTap != null && openings.isNotEmpty) {
          children.add(_doorButtons(openings, onDoorTap));
        }
        if (widget.editSection != null) children.add(widget.editSection!);
      } else {
        for (final item in items) {
          children.add(LootItemRow(item: item, trailingLabel: 'Loot here'));
        }
        if (doors.isNotEmpty) {
          children.add(Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text('Doors',
                    style: kitInter(13, color: DelveColors.muted)),
              ),
              for (final o in doors)
                if (widget.onDoorTap == null)
                  DoorChip(opening: o, room: room)
                else
                  _DoorButton(
                      opening: o,
                      room: room,
                      // A phone touch target round the small chip.
                      minHeight: 44,
                      onTap: () => widget.onDoorTap!(o)),
            ],
          ));
        }
        if (widget.editSection != null) children.add(widget.editSection!);
      }
      children.add(_notesField());
    }

    final gap = dense ? 10.0 : 12.0;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    );
    if (!dense) return column;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: DelveColors.surfaceContainer,
        borderRadius: BorderRadius.circular(DelveRadii.card),
        border: Border.all(color: DelveColors.primaryBorder),
      ),
      child: column,
    );
  }

  Widget _doorButtons(List<Opening> openings, ValueChanged<Opening> onTap) =>
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Doors',
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ExcludeSemantics(
                child: Text('Doors',
                    style: kitInter(12, color: DelveColors.muted)),
              ),
            ),
            for (final o in openings)
              _DoorButton(opening: o, room: widget.room, onTap: () => onTap(o)),
          ],
        ),
      );

  Widget _chips(String title) {
    final d = widget.dungeon;
    final room = widget.room;
    final options = RoomDetail.purposeOptions(d, room);
    final fallback = RoomDetail.defaultPurpose(d, room);
    final current = widget.purpose ?? fallback;
    final bleed = widget.chipBleed ?? (widget.dense ? 14.0 : 16.0);
    final height = widget.dense ? null : 36.0;
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: height ?? DelveDensity.of(context).pillHeight,
        child: OverflowBox(
          minWidth: constraints.maxWidth + 2 * bleed,
          maxWidth: constraints.maxWidth + 2 * bleed,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: bleed),
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Room purpose',
              child: Row(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    DelvePill(
                      label: options[i],
                      selected: options[i] == current,
                      height: height,
                      fontSize: widget.dense ? null : 13,
                      horizontalPadding: widget.dense ? null : 12,
                      onTap: () => _pick(options[i], current, fallback),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _notesField() {
    final dense = widget.dense;
    final radius = dense ? DelveRadii.control : DelveRadii.controlLarge;
    final rows = dense ? 3 : 2;
    final fontSize = dense ? 13.0 : 14.0;
    const none = InputBorder.none;
    final field = DelveFocusRing(
      focused: _notesFocus.hasFocus,
      radius: radius,
      child: Container(
        decoration: BoxDecoration(
          color: DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: _notes,
            focusNode: _notesFocus,
            minLines: rows,
            maxLines: rows,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: widget.onNotesChanged,
            style: kitInter(fontSize, height: 1.4),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              // Read as the field's hint (below), not folded into its
              // name. Styled as InputDecorator styles a hintText.
              hint: ExcludeSemantics(
                child: Text('Read-aloud text, monsters, hooks',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge!
                        .merge(kitInter(fontSize, height: 1.4))
                        .merge(Theme.of(context).inputDecorationTheme.hintStyle)
                        .merge(kitInter(fontSize,
                            height: 1.4, color: DelveColors.muted))),
              ),
              contentPadding: dense
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
              disabledBorder: none,
              errorBorder: none,
              focusedErrorBorder: none,
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text('DM notes',
              style: kitInter(dense ? 12 : 13, color: DelveColors.muted)),
        ),
        const SizedBox(height: 6),
        MergeSemantics(
          child: Semantics(
            label: 'DM notes',
            hint: 'Read-aloud text, monsters, hooks',
            child: field,
          ),
        ),
      ],
    );
  }
}

/// "Floor 2" beside a room card's title (Main-Floors.dc.html): 20 px,
/// padding 0 7, r6, #0F141D on #232C3D, mono 11 #A3ADBF.
class _FloorTag extends StatelessWidget {
  const _FloorTag(this.floor);

  final int floor;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: DelveColors.outline),
        ),
        child: Text('Floor $floor',
            style: DelveText.mono(11, color: DelveColors.onSurfaceVariant)),
      );
}

/// A [DoorChip] that is a button: selects that door ("Door, west wall").
class _DoorButton extends StatelessWidget {
  const _DoorButton(
      {required this.opening,
      required this.room,
      required this.onTap,
      this.minHeight = 0});

  final Opening opening;
  final Room room;
  final VoidCallback onTap;

  /// The tap target's least height; the chip is centred in it.
  final double minHeight;

  @override
  Widget build(BuildContext context) => DelveTapTarget(
        onTap: onTap,
        semanticLabel: '${DoorChip.typeLabel(opening.type)}, '
            '${opening.sideOf(room).label} wall',
        focusRadius: DelveRadii.small,
        builder: (context, state) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ExcludeSemantics(
                child: DoorChip(opening: opening, room: room)),
          ),
        ),
      );
}

/// One row of the desktop Rooms list (Main.dc.html line 235): paper
/// number tile, the room's label, mono dimensions and a gem per item in
/// the room. Selected rows take a brass border on a brass 8 % tint.
class RoomRow extends StatelessWidget {
  /// A row for [room]; [onTap] selects it. [purpose] overrides the label
  /// as in [RoomDetail].
  const RoomRow({
    super.key,
    required this.dungeon,
    required this.room,
    required this.selected,
    required this.onTap,
    this.purpose,
  });

  final Dungeon dungeon;
  final Room room;
  final bool selected;
  final VoidCallback onTap;
  final String? purpose;

  static const _selectedFill = Color(0x14E2A84B); // brass at 8 %

  @override
  Widget build(BuildContext context) {
    final label = purpose ?? dungeon.roomLabel(room);
    final items = dungeon.loot.itemsInRoom(room.number);
    final dims = '${room.width}×${room.height} sq · '
        '${room.widthFt}×${room.heightFt} ft';
    final n = items.length;
    return DelveTapTarget(
      onTap: onTap,
      selected: selected,
      semanticLabel: 'Room ${room.number}, $label, '
          '${room.width} by ${room.height} squares'
          '${n == 0 ? '' : ', $n item${n == 1 ? '' : 's'}'}',
      focusRadius: DelveRadii.control,
      builder: (context, state) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? _selectedFill : DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(DelveRadii.control),
          border: Border.all(
              color: selected ? DelveColors.primary : DelveColors.outline),
        ),
        child: Row(
          children: [
            RoomBadge(
                number: room.number, style: RoomBadgeStyle.paper, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitInter(14, weight: FontWeight.w600)),
                  const SizedBox(height: 1),
                  Text(dims,
                      style: DelveText.mono(12, color: DelveColors.muted)),
                ],
              ),
            ),
            if (items.isNotEmpty) ...[
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      RarityDiamond(rarity: items[i].rarity, size: 8),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
