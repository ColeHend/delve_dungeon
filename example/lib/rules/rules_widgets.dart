import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// Small building blocks of the House rules page (Rules.dc.html), made from
// the design kit: the card, the bordered table, range cells, the rarity
// menu button, the dashed "Add item" button and the brass notice.

/// Inter at an exact size and weight (google_fonts registers one family per
/// weight, so a weight change needs a fresh style). Bundled weights only:
/// 400, 500, 600, 700. Letter spacing is 0 (CSS `normal`) unless given,
/// rather than inherited from the Material text theme, so the table
/// column minimums measured with it match what is drawn.
TextStyle rulesInter(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = DelveColors.onSurface,
  double height = DelveText.interNormal,
  double letterSpacing = 0,
}) =>
    GoogleFonts.getFont('Inter',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing);

/// The aside's gold border: rgba(226,168,75,0.35) (Rules.dc.html line 150).
const kRulesAsideBorder = Color(0x59E2A84B);

/// The "Add item" button's dashed border colour (line 125).
const kRulesDashed = DelveColors.handle;

/// A House rules card (Rules.dc.html line 51): padding 18, r16, #131924,
/// #232C3D border, gap 12 (16 for the aside); a 16/600 title over a
/// 13/1.45 #A3ADBF description (gap 4), then [children].
class RulesCard extends StatelessWidget {
  /// A card titled [title].
  const RulesCard({
    super.key,
    required this.title,
    required this.description,
    required this.children,
    this.gap = 12,
    this.borderColor = DelveColors.outline,
  });

  /// The h2.
  final String title;

  /// The line under the title.
  final String description;

  /// The card's content, [gap] apart.
  final List<Widget> children;

  /// Space between the heading block and each child.
  final double gap;

  /// The 1 px border (the aside's is gold).
  final Color borderColor;

  // A focus group: Tab finishes this card's fields before the next card.
  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
          child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: DelveColors.surface,
          borderRadius: BorderRadius.circular(DelveRadii.cardLarge),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child:
                  Text(title, style: rulesInter(16, weight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
            Text(description,
                style: rulesInter(13,
                    height: 1.45, color: DelveColors.onSurfaceVariant)),
            for (final child in children) ...[
              SizedBox(height: gap),
              child,
            ],
          ],
        ),
      ));
}

/// One column of a [RulesTable]: its header, its share of the width (the
/// artboard's `width: 34%`) and the narrowest it may get (the widest cell's
/// content, so CSS's automatic table layout can take width from the other
/// columns rather than squeeze this one).
@immutable
class RulesColumn {
  /// A column headed [header], [fraction] of the table wide, at least
  /// [minWidth] (cell padding included).
  const RulesColumn(this.header, this.fraction, {this.minWidth = 0});

  /// Header text (drawn upper case).
  final String header;

  /// Share of the table width, 0 to 1.
  final double fraction;

  /// Narrowest width, including the 12 + 12 px cell padding.
  final double minWidth;
}

/// Column widths for a table [width] wide: each column's [fraction], but
/// no column under its [RulesColumn.minWidth]; what that takes comes off
/// the other columns in proportion to their spare width.
List<double> rulesColumnWidths(List<RulesColumn> columns, double width) {
  final widths = [for (final c in columns) c.fraction * width];
  var deficit = 0.0;
  for (var i = 0; i < columns.length; i++) {
    if (widths[i] < columns[i].minWidth) {
      deficit += columns[i].minWidth - widths[i];
      widths[i] = columns[i].minWidth;
    }
  }
  if (deficit > 0) {
    final spare = [
      for (var i = 0; i < columns.length; i++)
        math.max(0.0, widths[i] - columns[i].minWidth),
    ];
    final total = spare.fold<double>(0, (a, b) => a + b);
    if (total > 0) {
      final take = math.min(deficit, total);
      for (var i = 0; i < columns.length; i++) {
        widths[i] -= take * spare[i] / total;
      }
    }
  }
  return widths;
}

/// The design's `.t` table (Rules.dc.html lines 21-23): r10, a #232C3D
/// border clipping its corners, cells padded 8 x 12 with a #232C3D rule
/// under every row but the last, and a #0F141D header row in 11/600 upper
/// case, letter spacing 1.2, #8792A8. Cells sit vertically centred.
///
/// The first cell of each row is the row header (`<th scope="row">`,
/// 14/600 when it is text).
class RulesTable extends StatelessWidget {
  /// A table with [columns] and [rows] (one widget per column each).
  const RulesTable({super.key, required this.columns, required this.rows});

  /// The columns, left to right.
  final List<RulesColumn> columns;

  /// The body rows.
  final List<List<Widget>> rows;

  static const _rule = BorderSide(color: DelveColors.outline);

  Widget _row(List<double> widths, List<Widget> cells,
          {required bool last, Color? color}) =>
      Container(
        decoration: BoxDecoration(
          color: color,
          border: last ? null : const Border(bottom: _rule),
        ),
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++)
              SizedBox(
                width: widths[i],
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: cells[i],
                  ),
                ),
              ),
          ],
        ),
      );

  /// [columns] with each minimum raised to fit its header text at the
  /// current text size, so a header is never cut: a table too narrow for
  /// its headers stacks instead.
  List<RulesColumn> _fitted(BuildContext context) {
    final style = DelveText.overline(letterSpacing: 1.2);
    // The row headers (first column) may wrap, but never mid-phrase into
    // one-word lines: the column fits at least their longest word.
    final rowHeaderWord = rulesInter(14, weight: FontWeight.w600);
    var longestWord = 0.0;
    for (final row in rows) {
      final first = row.isEmpty ? null : row.first;
      final text = first is RulesRowHeader
          ? first.text
          : (first is Text ? first.data : null);
      if (text != null) {
        for (final word in text.split(RegExp(r'\s+'))) {
          longestWord = math.max(
              longestWord, rulesTextWidth(context, word, rowHeaderWord));
        }
      }
    }
    return [
      for (var i = 0; i < columns.length; i++)
        RulesColumn(columns[i].header, columns[i].fraction,
            minWidth: math.max(
                math.max(
                    columns[i].minWidth,
                    rulesTextWidth(
                            context, columns[i].header.toUpperCase(), style) +
                        24),
                i == 0 ? longestWord + 24 : 0)),
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          // The 1 px border on each side.
          final inner = constraints.maxWidth - 2;
          final fitted = _fitted(context);
          final least = fitted.fold<double>(0, (sum, c) => sum + c.minWidth);
          return least <= inner ? _table(fitted, inner) : _stacked(context);
        },
      );

  /// Narrowest a stacked cell may be beside its label: two 44 px fields,
  /// the dash and their gaps (fields keep their size at any text scale).
  static const double _stackedCellMin = 112;

  /// Too narrow for the columns side by side (a phone; there is no phone
  /// artboard): each row becomes a block with its row header on top and
  /// every other cell on a line of its own after its column's header.
  Widget _stacked(BuildContext context) {
    final header = DelveText.overline(letterSpacing: 1.2);
    final labelWidth = columns
        .skip(1)
        .map((c) => rulesTextWidth(context, c.header.toUpperCase(), header))
        .fold<double>(0, math.max);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DelveRadii.control),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < rows.length; r++)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                border:
                    r == rows.length - 1 ? null : const Border(bottom: _rule),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  rows[r].first,
                  for (var c = 1; c < rows[r].length; c++) ...[
                    const SizedBox(height: 6),
                    // The cell sits beside its column's header (text cells
                    // wrap there), and drops under it only when the room
                    // left is narrower than a range of two fields (large
                    // text sizes).
                    LayoutBuilder(builder: (context, box) {
                      final label = SizedBox(
                        width: labelWidth + 1,
                        child: ExcludeSemantics(
                          child: Text(columns[c].header.toUpperCase(),
                              maxLines: 1, softWrap: false, style: header),
                        ),
                      );
                      if (box.maxWidth - labelWidth - 13 >= _stackedCellMin) {
                        return Row(
                          children: [
                            label,
                            const SizedBox(width: 12),
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: rows[r][c],
                              ),
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label,
                          const SizedBox(height: 4),
                          rows[r][c]
                        ],
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _table(List<RulesColumn> columns, double inner) {
    final widths = rulesColumnWidths(columns, inner);
    final header = DelveText.overline(letterSpacing: 1.2);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DelveRadii.control),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(
            widths,
            [
              for (final c in columns)
                Text(c.header.toUpperCase(),
                    maxLines: 1, softWrap: false, style: header),
            ],
            last: rows.isEmpty,
            color: DelveColors.surfaceSunken,
          ),
          for (var r = 0; r < rows.length; r++)
            _row(widths, rows[r], last: r == rows.length - 1),
        ],
      ),
    );
  }
}

/// A row header's text: 14/600 (`<th scope="row">`).
class RulesRowHeader extends StatelessWidget {
  /// The text [text].
  const RulesRowHeader(this.text, {super.key});

  /// What the header says.
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: rulesInter(14, weight: FontWeight.w600));
}

/// The artboard's 13 px #A3ADBF note text ("score", "All remaining").
Text rulesNote(String text, {Color color = DelveColors.onSurfaceVariant}) =>
    Text(text, style: rulesInter(13, color: color));

/// A table field (`.fld`, Rules.dc.html line 20): 30 px, 44 wide (56 for
/// gold), r7, #0F141D with a #2E3950 border, mono 13 centred. Digits only;
/// any number in 0..[max] applies at once (validate() reports the ones the
/// rules can't use).
class RulesField extends StatelessWidget {
  /// A field showing [value], named [label] for screen readers.
  const RulesField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.max = 999,
    this.width = 44,
    this.hint,
  });

  /// The number shown.
  final int value;

  /// The aria-label, e.g. "Small rooms, minimum".
  final String label;

  /// Read after the value, for text the table shows around the field
  /// ("loot score points" for "+ [3] score").
  final String? hint;

  /// Called with each typed number.
  final ValueChanged<int> onChanged;

  /// The largest number that applies (sets how many digits can be typed).
  final int max;

  /// Box width.
  final double width;

  @override
  Widget build(BuildContext context) => DelveNumberField(
        value: value,
        onChanged: onChanged,
        min: 0,
        max: max,
        semanticLabel: label,
        semanticHint: hint,
        width: width,
        compact: true,
      );
}

/// A field-shaped box that can't be edited: the first cap row's "1"
/// (every cap table starts at CR 1).
class RulesFixedField extends StatelessWidget {
  /// Shows [value], read as [label].
  const RulesFixedField({super.key, required this.value, required this.label});

  /// The number shown.
  final int value;

  /// The aria-label.
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        value: '$value',
        readOnly: true,
        textField: true,
        child: ExcludeSemantics(
          child: Container(
            width: 44,
            // 30 px, grown with the text size like DelveNumberField's.
            height: math.max(
                30.0, MediaQuery.textScalerOf(context).scale(13) * 1.32 + 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DelveColors.surfaceSunken,
              borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
              border: Border.all(color: DelveColors.outline),
            ),
            child: Text('$value',
                style: DelveText.mono(13, color: DelveColors.muted)),
          ),
        ),
      );
}

/// The dash between two range fields (`–`, #8792A8, hidden from screen
/// readers).
final Widget rulesDash = ExcludeSemantics(
  child: Text('–', style: rulesInter(14, color: DelveColors.muted)),
);

/// Width of [text] in [style] on one line (table column minimums), at
/// the text size the user chose (MediaQuery's text scaler), rounded up so
/// a column never comes out a fraction of a pixel short.
double rulesTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final w = painter.width.ceilToDouble();
  painter.dispose();
  return w;
}

/// Range fields in a row, gap 6 (Rules.dc.html line 56): [children]
/// separated by 6 px.
class RulesRange extends StatelessWidget {
  /// A row of [children], gap 6.
  const RulesRange({super.key, required this.children, this.wrap = false});

  /// Fields, dashes and notes.
  final List<Widget> children;

  /// Wraps onto more lines when narrow (the Dead end row's
  /// `flex-wrap: wrap`).
  final bool wrap;

  // One line while it fits (a Wrap is as wide as its line, like a
  // min-size Row); when the cell is too narrow (large text), the rest
  // goes on a second line instead of overflowing. [wrap] keeps the old
  // name for rows the design itself lets wrap.
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
}

/// A rarity name with its 8 px diamond, gap 8, 600 in the rarity colour
/// (Rules.dc.html line 69).
class RulesRarityLabel extends StatelessWidget {
  /// Shows [rarity].
  const RulesRarityLabel(this.rarity, {super.key, this.size = 14});

  /// The rarity.
  final Rarity rarity;

  /// Font size.
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RarityDiamond(rarity: rarity, size: 8),
          const SizedBox(width: 8),
          Flexible(
            child: Text(rarity.label,
                style: rulesInter(size,
                    weight: FontWeight.w600, color: rarity.color)),
          ),
        ],
      );
}

/// One choice in a [RulesMenuButton].
@immutable
class RulesMenuOption<T> {
  /// [value], shown as [label] with an optional rarity diamond.
  const RulesMenuOption(this.value, this.label, {this.rarity});

  /// What picking it gives.
  final T value;

  /// Its text.
  final String label;

  /// Draws a diamond and colours the label in this rarity.
  final Rarity? rarity;
}

/// A menu button in the kit's look (the Export menu's panel, top_bar.dart):
/// the button is drawn by [buttonBuilder]; the menu is a #182030 panel, r10,
/// #2E3950 border, padding 4, with 36 px rows (Inter 13/600) that light
/// #1B2332 on hover or focus. The current option carries a check.
///
/// Opening focuses the selected row; arrows move, Enter picks, Escape
/// closes.
class RulesMenuButton<T> extends StatefulWidget {
  /// A menu of [options] around the button [buttonBuilder] draws.
  const RulesMenuButton({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.semanticLabel,
    required this.buttonBuilder,
    this.optionKeyPrefix,
  });

  /// The choices, top to bottom.
  final List<RulesMenuOption<T>> options;

  /// The current value.
  final T selected;

  /// Called with the picked value.
  final ValueChanged<T> onSelected;

  /// The button's accessible name, e.g. "Cap for CR 1 to 4: Rare".
  final String semanticLabel;

  /// Draws the button face.
  final Widget Function(BuildContext context, DelveTapState state)
      buttonBuilder;

  /// When given, each row gets the key `<prefix>-<index>`.
  final String? optionKeyPrefix;

  @override
  State<RulesMenuButton<T>> createState() => _RulesMenuButtonState<T>();
}

class _RulesMenuButtonState<T> extends State<RulesMenuButton<T>> {
  final _controller = MenuController();
  final _selectedNode = FocusNode(debugLabel: 'Rules menu selected row');

  @override
  void dispose() {
    _selectedNode.dispose();
    super.dispose();
  }

  void _toggle() =>
      _controller.isOpen ? _controller.close() : _controller.open();

  ButtonStyle _itemStyle() => ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(150, 36)),
        maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 36)),
        padding:
            const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        textStyle:
            WidgetStatePropertyAll(rulesInter(13, weight: FontWeight.w600)),
        foregroundColor: const WidgetStatePropertyAll(DelveColors.onSurface),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)
                ? DelveColors.controlRaised
                : const Color(0x00000000)),
        overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
        // Material menus show the click cursor on the web only.
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DelveRadii.small)))),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );

  @override
  Widget build(BuildContext context) => MenuAnchor(
        controller: _controller,
        onOpen: () => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _controller.isOpen) _selectedNode.requestFocus();
        }),
        alignmentOffset: const Offset(0, 6),
        style: const MenuStyle(
          backgroundColor: WidgetStatePropertyAll(DelveColors.surfaceContainer),
          surfaceTintColor: WidgetStatePropertyAll(Color(0x00000000)),
          shadowColor: WidgetStatePropertyAll(Color(0x66000000)),
          elevation: WidgetStatePropertyAll(8),
          padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DelveRadii.control)),
            side: BorderSide(color: DelveColors.outlineStrong),
          )),
        ),
        menuChildren: [
          for (var i = 0; i < widget.options.length; i++)
            _option(i, widget.options[i]),
        ],
        builder: (context, controller, _) => DelveTapTarget(
          onTap: _toggle,
          semanticLabel: widget.semanticLabel,
          expanded: controller.isOpen,
          // The menu buttons fill on hover themselves.
          hoverOverlay: false,
          focusRadius: DelveRadii.toggleDesktop,
          builder: widget.buttonBuilder,
        ),
      );

  Widget _option(int i, RulesMenuOption<T> o) {
    final selected = o.value == widget.selected;
    // One node per row, carrying which option is current.
    return MergeSemantics(
        child: Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: MenuItemButton(
        key: widget.optionKeyPrefix == null
            ? null
            : ValueKey('${widget.optionKeyPrefix}-$i'),
        focusNode: selected ? _selectedNode : null,
        style: _itemStyle(),
        leadingIcon: SizedBox(
          width: 12,
          child: o.rarity == null
              ? null
              : Center(child: RarityDiamond(rarity: o.rarity!, size: 8)),
        ),
        trailingIcon: SizedBox(
          width: 16,
          height: 16,
          child: selected ? const CustomPaint(painter: _CheckPainter()) : null,
        ),
        onPressed: () => widget.onSelected(o.value),
        child: Text(o.label,
            style: rulesInter(13,
                weight: FontWeight.w600,
                color: o.rarity?.color ?? DelveColors.onSurface)),
      ),
    ));
  }
}

/// A 16 px brass check mark for the selected menu row.
class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 16;
    canvas.drawPath(
      Path()
        ..moveTo(3.5 * s, 8.5 * s)
        ..lineTo(6.5 * s, 11.5 * s)
        ..lineTo(12.5 * s, 4.5 * s),
      Paint()
        ..color = DelveColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => false;
}

/// Paints a dashed rounded-rectangle border (CSS `border: 1px dashed`).
class DashedBorderPainter extends CustomPainter {
  /// A [color] dashed border with corner [radius].
  const DashedBorderPainter(
      {required this.color, required this.radius, this.dash = 3});

  /// Stroke colour.
  final Color color;

  /// Corner radius.
  final double radius;

  /// Dash and gap length (Chrome draws 1 px dashed borders as about 3 on,
  /// 3 off).
  final double dash;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(0.5), Radius.circular(radius - 0.5));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash * 2;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) =>
      old.color != color || old.radius != radius || old.dash != dash;
}

/// The aside's brass button (Rules.dc.html line 159): 44 px, r12, #E2A84B,
/// #1B1408 14/700, full width; lightens to #F2C67D on hover. Disabled at
/// opacity .45.
class RulesBrassButton extends StatelessWidget {
  /// A button labelled [label].
  const RulesBrassButton({super.key, required this.label, this.onPressed});

  /// Its text.
  final String label;

  /// Null disables it.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onPressed != null,
        child: DelveTapTarget(
          onTap: onPressed,
          // The fill lightens on hover itself.
          hoverOverlay: false,
          focusRadius: DelveRadii.controlLarge,
          // 44 px at least; large text wraps the label to a second line.
          builder: (context, state) => AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: state.hovered || state.pressed
                  ? DelveColors.primaryHover
                  : DelveColors.primary,
              borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
            ),
            child: Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: rulesInter(14,
                    weight: FontWeight.w700, color: DelveColors.onPrimary)),
          ),
        ),
      );
}

/// A brass-tinted notice (the kit's callout in brass; drawn without
/// actions in Landing-Details.dc.html, "House rules notice"): padding
/// 10 x 12, r10, brass at 7 % fill and 40 % border, 13/1.4 #E8ECF3 text,
/// then 30 px r8 action buttons (gap 8) when there are any.
class RulesNotice extends StatelessWidget {
  /// A notice reading [message] with [actions] (label, callback; none for
  /// a notice that only informs).
  const RulesNotice(
      {super.key, required this.message, this.actions = const []});

  /// What it says.
  final String message;

  /// Buttons under the text; empty for none.
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: DelveColors.primaryTint,
          borderRadius: BorderRadius.circular(DelveRadii.control),
          border: Border.all(color: DelveColors.primaryBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: rulesInter(13, height: 1.4)),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (label, onTap) in actions)
                    DelveTapTarget(
                      onTap: onTap,
                      hoverOverlay: false,
                      focusRadius: DelveRadii.small,
                      builder: (context, state) => Container(
                        constraints: const BoxConstraints(minHeight: 30),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: state.hovered || state.pressed
                              ? DelveColors.primaryTint
                              : null,
                          borderRadius: BorderRadius.circular(DelveRadii.small),
                          border: Border.all(color: DelveColors.primaryBorder),
                        ),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: Text(label,
                              style: rulesInter(12,
                                  weight: FontWeight.w600,
                                  color: DelveColors.primary)),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
}

/// A text input for a new pool item (the "Add item" button turned into a
/// field): 38 px, r9, #0F141D, #2E3950 border, Inter 13. Enter submits,
/// Escape cancels.
class RulesTextInput extends StatefulWidget {
  /// An autofocused input read as [label].
  const RulesTextInput({
    super.key,
    required this.label,
    required this.onSubmitted,
    required this.onCancel,
    this.onEscape,
  });

  /// Its accessible name, e.g. "New Common item".
  final String label;

  /// Called with the text on Enter.
  final ValueChanged<String> onSubmitted;

  /// Called when focus leaves an empty input, and on Escape unless
  /// [onEscape] is given.
  final VoidCallback onCancel;

  /// Called on Escape instead of [onCancel] (focus is still in the field,
  /// so the caller can hand it back to the button that opened it).
  final VoidCallback? onEscape;

  @override
  State<RulesTextInput> createState() => _RulesTextInputState();
}

class _RulesTextInputState extends State<RulesTextInput> {
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'Rules new item');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    // TextField.autofocus does nothing while another node has focus (the
    // field just edited, or the Add item button being replaced), so ask.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onFocus() {
    if (!_focus.hasFocus && _controller.text.trim().isEmpty) {
      widget.onCancel();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape):
              widget.onEscape ?? widget.onCancel,
        },
        child: DelveFocusRing(
          focused: _focus.hasFocus,
          radius: DelveRadii.toggle,
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: DelveColors.surfaceSunken,
              borderRadius: BorderRadius.circular(DelveRadii.toggle),
              border: Border.all(color: DelveColors.outlineStrong),
            ),
            child: Semantics(
              label: widget.label,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                decoration: null,
                maxLines: 1,
                maxLength: HouseRules.maxItemNameLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter: (context,
                        {required currentLength,
                        required isFocused,
                        maxLength}) =>
                    null,
                textInputAction: TextInputAction.done,
                cursorColor: DelveColors.primary,
                style: rulesInter(13, height: 1.3),
                onSubmitted: widget.onSubmitted,
                // Keep focus on Enter: a refused name stays editable and
                // Escape still cancels (an accepted one removes the field).
                onEditingComplete: () {},
              ),
            ),
          ),
        ),
      );
}
