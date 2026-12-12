import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// What happened to an exported map image.
enum ExportOutcome {
  /// Written to a file the user picked.
  saved,

  /// Handed to the system share sheet.
  shared,

  /// The user closed the save dialog or share sheet.
  cancelled,

  /// Something went wrong (logged).
  failed,
}

/// Saves or shares a PNG of the map. The app uses [PlatformMapExporter];
/// tests use [FakeMapExporter].
abstract class MapExporter {
  /// Saves (desktop) or shares (phone) [bytes], a PNG, proposing
  /// [suggestedName] as the file name. Never throws: errors come back as
  /// [ExportOutcome.failed].
  Future<ExportOutcome> savePng(Uint8List bytes, String suggestedName);
}

/// The real exporter: the system share sheet on Android and iOS
/// (share_plus), a save dialog everywhere else (file_selector).
class PlatformMapExporter implements MapExporter {
  /// Creates the exporter.
  const PlatformMapExporter();

  /// Whether [platform] shares the image instead of saving it.
  static bool sharesOn(TargetPlatform platform) =>
      platform == TargetPlatform.android || platform == TargetPlatform.iOS;

  static const _pngGroup = XTypeGroup(
    label: 'PNG image',
    extensions: ['png'],
    mimeTypes: ['image/png'],
    uniformTypeIdentifiers: ['public.png'],
  );

  @override
  Future<ExportOutcome> savePng(Uint8List bytes, String suggestedName) async {
    try {
      if (!kIsWeb && sharesOn(defaultTargetPlatform)) {
        final result = await SharePlus.instance.share(ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'image/png', name: suggestedName),
          ],
          fileNameOverrides: [suggestedName],
        ));
        return result.status == ShareResultStatus.dismissed
            ? ExportOutcome.cancelled
            : ExportOutcome.shared;
      }
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: const [_pngGroup],
      );
      if (location == null) return ExportOutcome.cancelled;
      var path = location.path;
      // Add the extension only when that cannot replace a file the save
      // dialog never asked about.
      if (!path.toLowerCase().endsWith('.png') &&
          !File('$path.png').existsSync()) {
        path = '$path.png';
      }
      await XFile.fromData(bytes, mimeType: 'image/png', name: suggestedName)
          .saveTo(path);
      return ExportOutcome.saved;
    } catch (e, stack) {
      debugPrint('Map export failed: $e\n$stack');
      return ExportOutcome.failed;
    }
  }
}

/// One [FakeMapExporter.savePng] call.
@immutable
class ExportCall {
  /// A recorded call.
  const ExportCall(this.bytes, this.suggestedName);

  /// The PNG bytes passed in.
  final Uint8List bytes;

  /// The proposed file name.
  final String suggestedName;
}

/// A [MapExporter] for tests: records each call and answers [outcome].
class FakeMapExporter implements MapExporter {
  /// A fake answering [outcome] (default [ExportOutcome.saved]).
  FakeMapExporter({this.outcome = ExportOutcome.saved});

  /// What the next calls return.
  ExportOutcome outcome;

  /// Every call so far, oldest first.
  final List<ExportCall> calls = [];

  @override
  Future<ExportOutcome> savePng(Uint8List bytes, String suggestedName) async {
    calls.add(ExportCall(bytes, suggestedName));
    return outcome;
  }
}

/// Provides the app's [MapExporter] to the tree.
class MapExporterScope extends InheritedWidget {
  /// Makes [exporter] available below.
  const MapExporterScope(
      {super.key, required this.exporter, required super.child});

  /// The exporter.
  final MapExporter exporter;

  /// The nearest exporter, or a [PlatformMapExporter] when there is none.
  static MapExporter of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MapExporterScope>()?.exporter ??
      const PlatformMapExporter();

  @override
  bool updateShouldNotify(MapExporterScope oldWidget) =>
      exporter != oldWidget.exporter;
}
