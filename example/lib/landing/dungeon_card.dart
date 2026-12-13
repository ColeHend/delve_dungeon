import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/saved_dungeon.dart';
import 'dungeon_actions.dart';
import 'time_ago.dart';

/// What the landing shows about one saved dungeon, written out once for
/// the card, its spoken label and the actions sheet's header.
@immutable
class DungeonSummary {
  /// The summary of [entry], whose map is [dungeon] (the library's
  /// preview), edited as seen from [now].
  DungeonSummary(SavedDungeon entry, Dungeon dungeon, DateTime now)
      : name = entry.displayName,
        meta = '${entry.params.size.label} · '
            '${dungeon.floors.length > 1 ? '${dungeon.floors.length} floors · ' : ''}'
            '${dungeon.totalRooms} rooms · CR ${entry.params.cr}',
        metaSpoken = '${entry.params.size.label}, '
            '${dungeon.floors.length > 1 ? '${dungeon.floors.length} floors, ' : ''}'
            '${dungeon.totalRooms} '
            '${dungeon.totalRooms == 1 ? 'room' : 'rooms'}, '
            'CR ${entry.params.cr}',
        edited = 'Edited ${timeAgo(entry.updated, now)}',
        editedSpoken = 'edited ${timeAgoSpoken(entry.updated, now)}';

  /// The display name ([SavedDungeon.displayName]).
  final String name;

  /// "Large · 8 rooms · CR 6": the size, the rooms the map placed and the
  /// challenge rating. Several floors add their count and total every
  /// floor's rooms: "Large · 3 floors · 24 rooms · CR 6".
  final String meta;

  /// [meta] as a screen reader should say it: "Large, 8 rooms, CR 6" (a
  /// "·" is read as "dot").
  final String metaSpoken;

  /// "Edited 2 h ago" ([timeAgo]).
  final String edited;

  /// "edited 2 hours ago" ([timeAgoSpoken]).
  final String editedSpoken;

  /// The open target's accessible name: "Undercroft of the Weeping Bell,
  /// Large, 8 rooms, CR 6, edited 2 hours ago".
  String get spoken => '$name, $metaSpoken, $editedSpoken';

  /// The actions button's accessible name: "Actions for <name>". Display
  /// names are unique in the library, so this is unique per row.
  String get actionsLabel => 'Actions for $name';
}

/// The map thumbnail: [dungeon]'s players view (no traps, secret doors,
/// loot or pins) in [palette], scaled into a [size] square as the
/// artboards scale a 200 px map (a 25 x 25 grid at 8 px cells). A grid
/// that is not square is centred. Decorative: the card's label says what
/// it shows.
class DungeonThumbnail extends StatelessWidget {
  /// A [size] square thumbnail of [dungeon].
  const DungeonThumbnail(
      {super.key,
      required this.dungeon,
      required this.palette,
      required this.size});

  /// The map shown.
  final Dungeon dungeon;

  /// The entry's map style.
  final MapPalette palette;

  /// The side of the square.
  final double size;

  /// The side the map is drawn at before scaling (Landing.dc.html).
  static const double drawnSide = 200;

  @override
  Widget build(BuildContext context) {
    final layout = dungeon.layout;
    final cell = drawnSide / math.max(layout.width, layout.height);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: FittedBox(
          child: SizedBox.square(
            dimension: drawnSide,
            child: Center(
              child: DungeonMap(
                layout: layout,
                cellSize: cell,
                palette: palette,
                view: MapView.players,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One saved dungeon on the landing: a desktop card (Landing.dc.html) or a
/// phone row (Phone-Landing.dc.html).
///
/// Built as two siblings in a [Stack], so a screen reader reaches both:
///
/// * the open target, a [DelveTapTarget] labelled with the name and the
///   spoken summary ([DungeonSummary.spoken]), holding the thumbnail and
///   the text (name in Fraunces on one ellipsized line, the mono meta and
///   the "Edited" line);
/// * the actions button, a [DelveIconButton] with the horizontal "more"
///   icon labelled "Actions for <name>": a [DungeonActionsMenu] on desktop,
///   the [showDungeonActionsSheet] sheet on phones.
///
/// Desktop card: #131924, r14, 1 px #232C3D border; a 224 px #0A0E14 well
/// (top corners r13, 1 px #232C3D under it) with the 200 px thumbnail
/// centred under a 0 8 24 shadow; then padding 14 56 16 16 and a column
/// at gap 6: Fraunces 18/700 (line height 1.2), Mono 12 #A3ADBF and Inter
/// 12.5 #8792A8. The 36 x 34 kebab sits 10 from the right, centred on the
/// name line (233 from the top at normal text size). The grid gives the
/// card its height ([cardExtent]).
///
/// Phone row: at least 88 tall, padding 10 52 10 10, gap 12: a 68 px r10
/// #0A0E14 thumbnail and a column at gap 3: Fraunces 16/700 (1.15), Mono
/// 11.5 #A3ADBF and Inter 12.5 #8792A8. The 44 px kebab sits 4 from the
/// right, centred. Rows after the first get a 1 px #232C3D top border
/// ([divider]).
class DungeonCard extends StatelessWidget {
  /// The card or row ([desktop]) for [entry], whose map is [dungeon].
  /// [onOpen] opens it; [onAction] runs Rename, Duplicate or Delete.
  const DungeonCard({
    super.key,
    required this.entry,
    required this.dungeon,
    required this.now,
    required this.desktop,
    required this.onOpen,
    required this.onAction,
    this.divider = false,
    this.corners = BorderRadius.zero,
  });

  /// The saved dungeon.
  final SavedDungeon entry;

  /// Its map ([DungeonLibrary.preview]).
  final Dungeon dungeon;

  /// The time "Edited ..." is measured from (the library's clock).
  final DateTime now;

  /// A desktop card rather than a phone row.
  final bool desktop;

  /// Opens the dungeon.
  final VoidCallback onOpen;

  /// Runs one of the actions.
  final ValueChanged<DungeonAction> onAction;

  /// Phone rows only: draw the 1 px line above the row.
  final bool divider;

  /// Phone rows only: the row's corners, matching the list's rounded inner
  /// edge for the first and last rows ([phoneCorners]). The hover wash and
  /// the focus ring (drawn inside the row) follow them, so neither pokes
  /// past the list's r14 border.
  final BorderRadius corners;

  /// The inner radius of the phone list: r14 inside its 1 px border.
  static const double phoneInnerRadius = DelveRadii.card - 1;

  /// [corners] for row [index] of a phone list of [count] rows.
  static BorderRadius phoneCorners(int index, int count) {
    const r = Radius.circular(phoneInnerRadius);
    return BorderRadius.vertical(
      top: index == 0 ? r : Radius.zero,
      bottom: index == count - 1 ? r : Radius.zero,
    );
  }

  /// Height of the desktop well, its bottom border included.
  static const double wellHeight = 225;

  /// The desktop card's height at [scaler]: the well, the padding, the
  /// three text lines (scaled) and the 1 px borders. The landing's grid
  /// uses it as its `mainAxisExtent`, so the card grows with the text
  /// size instead of clipping.
  static double cardExtent(TextScaler scaler) =>
      2 + // borders
      wellHeight +
      14 +
      _desktopTextHeight(scaler) +
      16 +
      1; // rounding slack

  static double _nameLine(TextScaler s) => s.scale(18) * 1.2;

  static double _desktopTextHeight(TextScaler s) =>
      _nameLine(s) +
      6 +
      s.scale(12) * DelveText.monoNormal +
      6 +
      s.scale(12.5) * DelveText.interNormal;

  /// Key of the open target of the entry with [id].
  static ValueKey<String> openKey(String id) => ValueKey('dungeon-open-$id');

  /// Key of the actions button of the entry with [id].
  static ValueKey<String> actionsKey(String id) =>
      ValueKey('dungeon-actions-$id');

  @override
  Widget build(BuildContext context) {
    final summary = DungeonSummary(entry, dungeon, now);
    return desktop
        ? _desktopCard(context, summary)
        : _phoneRow(context, summary);
  }

  Widget _desktopCard(BuildContext context, DungeonSummary summary) {
    final scaler = MediaQuery.textScalerOf(context);
    // Centres the 34 px kebab on the name line: 233 at normal size.
    final kebabTop = wellHeight + 14 + _nameLine(scaler) / 2 - 17;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DelveColors.surface,
        borderRadius: BorderRadius.circular(DelveRadii.card),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DelveTapTarget(
              key: openKey(entry.id),
              onTap: onOpen,
              semanticLabel: summary.spoken,
              focusRadius: DelveRadii.card - 1,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: wellHeight,
                    alignment: Alignment.center,
                    clipBehavior: Clip.hardEdge,
                    decoration: const BoxDecoration(
                      color: DelveColors.mapWell,
                      borderRadius: BorderRadius.vertical(
                          top: Radius.circular(DelveRadii.card - 1)),
                      border: Border(
                          bottom: BorderSide(color: DelveColors.outline)),
                    ),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(boxShadow: [
                        BoxShadow(
                            color: Color(0x80000000),
                            offset: Offset(0, 8),
                            blurRadius: 24),
                      ]),
                      child: DungeonThumbnail(
                        dungeon: dungeon,
                        palette: entry.palette,
                        size: DungeonThumbnail.drawnSide,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 56, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(summary.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DelveText.display(18).copyWith(height: 1.2)),
                        const SizedBox(height: 6),
                        Text(summary.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DelveText.mono(12,
                                color: DelveColors.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        Text(summary.edited,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _edited()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: kebabTop,
              right: 10,
              child: DungeonActionsMenu(
                key: actionsKey(entry.id),
                label: summary.actionsLabel,
                onSelected: onAction,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _phoneRow(BuildContext context, DungeonSummary summary) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: divider
            ? const Border(top: BorderSide(color: DelveColors.outline))
            : null,
      ),
      child: Stack(
        children: [
          DelveTapTarget(
            key: openKey(entry.id),
            onTap: onOpen,
            semanticLabel: summary.spoken,
            focusRadius: 0,
            focusBorderRadius: corners,
            focusInset: true,
            builder: (context, state) => Container(
              constraints: const BoxConstraints(minHeight: 88),
              padding: const EdgeInsets.fromLTRB(10, 10, 52, 10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(DelveRadii.control),
                    child: ColoredBox(
                      color: DelveColors.mapWell,
                      child: DungeonThumbnail(
                        dungeon: dungeon,
                        palette: entry.palette,
                        size: 68,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(summary.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DelveText.headerTitleSmall()),
                        const SizedBox(height: 3),
                        Text(summary.meta,
                            style: DelveText.mono(11.5,
                                color: DelveColors.onSurfaceVariant)),
                        const SizedBox(height: 3),
                        Text(summary.edited, style: _edited()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: 4,
            child: Center(
              child: DelveIconButton(
                key: actionsKey(entry.id),
                icon: const DelveIcon(DelveIcons.more),
                tooltip: 'Actions',
                semanticLabel: summary.actionsLabel,
                size: DelveIconButtonSize.phone,
                onPressed: () async {
                  final action = await showDungeonActionsSheet(
                    context,
                    summary: summary,
                  );
                  if (action != null) onAction(action);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static TextStyle _edited() => GoogleFonts.getFont('Inter',
      fontSize: 12.5, height: DelveText.interNormal, color: DelveColors.muted);
}
