import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny string key-value store behind [DelvePrefs], so tests can swap the
/// platform plugin for [MemoryPrefsStore].
abstract class PrefsStore {
  /// The value stored under [key], or null.
  Future<String?> getString(String key);

  /// Stores [value] under [key].
  Future<void> setString(String key, String value);
}

/// [PrefsStore] on the shared_preferences plugin (the async API, which
/// reads and writes the platform store directly instead of caching).
class SharedPrefsStore implements PrefsStore {
  /// A store on [prefs], or on a new [SharedPreferencesAsync].
  SharedPrefsStore([SharedPreferencesAsync? prefs])
      : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> getString(String key) => _prefs.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);
}

/// [PrefsStore] in memory, for tests. Pass [values] to start with them;
/// [values] is the live map, so a test can read what was written.
class MemoryPrefsStore implements PrefsStore {
  /// A store holding [values] (empty by default).
  MemoryPrefsStore([Map<String, String>? values]) : values = values ?? {};

  /// Everything stored, by key.
  final Map<String, String> values;

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

/// The demo's saved settings: the map style today, house rules from the
/// next phase on. Values are read once by [load] and cached; setters update
/// the cache at once and write through to the [store].
class DelvePrefs {
  /// Preferences over [store] with every value at its default; use [load]
  /// to read what was saved.
  DelvePrefs(this.store);

  /// Key of the map style (a [MapPalette.name]).
  static const paletteKey = 'delve.palette';

  /// Where the values live.
  final PrefsStore store;

  MapPalette _palette = MapPalette.classicBlue;

  /// Reads the saved values from [store] (default: [SharedPrefsStore]).
  ///
  /// Never throws: if the store cannot be made or read (no plugin in a
  /// test host, a corrupt file), the values stay at their defaults.
  static Future<DelvePrefs> load([PrefsStore? store]) async {
    PrefsStore s;
    try {
      s = store ?? SharedPrefsStore();
    } catch (e) {
      debugPrint('DelvePrefs: no preference store ($e); using defaults');
      s = MemoryPrefsStore();
    }
    final prefs = DelvePrefs(s);
    try {
      prefs._palette = paletteByName(await s.getString(paletteKey));
    } catch (e) {
      debugPrint('DelvePrefs: could not read preferences ($e)');
    }
    return prefs;
  }

  /// The [MapPalette] called [name], or [MapPalette.classicBlue] for null
  /// or an unknown name.
  static MapPalette paletteByName(String? name) => MapPalette.all.firstWhere(
        (p) => p.name == name,
        orElse: () => MapPalette.classicBlue,
      );

  /// The saved map style ([MapPalette.classicBlue] until one is saved).
  MapPalette get palette => _palette;

  /// Saves the map style. A failed write is logged, not thrown.
  Future<void> setPalette(MapPalette palette) async {
    _palette = palette;
    try {
      await store.setString(paletteKey, palette.name);
    } catch (e) {
      debugPrint('DelvePrefs: could not save the map style ($e)');
    }
  }
}
