/// The map editing tools the design draws on phone and desktop
/// (Main-Edit-Details.dc.html: tools and their hotkeys).
enum DelveTool {
  select('Select', 'V'),
  drawRoom('Draw room', 'R'),
  drawCorridor('Draw corridor', 'C'),
  placeDoor('Place door', 'D'),
  placeTrap('Place trap', 'T'),
  placeStairs('Place stairs', 'S'),
  erase('Erase', 'E');

  const DelveTool(this.label, this.hotkey);

  /// Button label and tooltip, as in the artboards.
  final String label;

  /// The key that picks the tool on desktop, shown in tooltips as
  /// "Draw room (R)" (Main-Edit-Details.dc.html).
  final String hotkey;

  /// Whether the tool does anything yet in the app. `ToolPalette` no longer
  /// reads this (it takes `enabledTools`); it goes once both hosts edit.
  bool get enabled => this == DelveTool.select;
}
