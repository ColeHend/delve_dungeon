/// The map editing tools the design draws on phone and desktop.
///
/// Only [select] works for now; the others are shown disabled until map
/// editing exists.
enum DelveTool {
  select('Select'),
  drawRoom('Draw room'),
  drawCorridor('Draw corridor'),
  placeDoor('Place door'),
  placeTrap('Place trap'),
  erase('Erase');

  const DelveTool(this.label);

  /// Button label and tooltip, as in the artboards.
  final String label;

  /// Whether the tool does anything yet.
  bool get enabled => this == DelveTool.select;
}
