import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'prefs.dart';
import 'saved_dungeon.dart';

/// Saves [SavedDungeon]s in a [PrefsStore]: one record per entry under
/// [keyFor] (`delve.dungeon.<id>`) and an index of ids under [indexKey]
/// (`delve.dungeons`, a JSON list of strings).
///
/// The index keeps every id it was given, including ids whose records no
/// longer decode (a damaged record, or one from a newer version of the
/// app). Those are skipped by [load] and logged, but never deleted, and
/// the index is always rewritten from the full list, so a later [save] or
/// [delete] never orphans them.
///
/// Writes go through one serial queue: each starts after the one before
/// it has finished, so overlapping saves land in the order they were made.
/// [save] of a new entry writes its record before the index, and [delete]
/// writes the index before removing the record, so a crash in between
/// leaves at worst an unlisted record, never a listed id with no record.
/// Nothing here throws: failures are logged.
class SavedDungeonStore {
  /// A store over [prefs]. Call [load] before saving, so the index starts
  /// from what is already saved.
  SavedDungeonStore(this.prefs);

  /// Key of the index: a JSON list of entry ids.
  static const indexKey = 'delve.dungeons';

  /// Prefix of an entry's record key.
  static const recordPrefix = 'delve.dungeon.';

  /// Key of the record of the entry with [id].
  static String keyFor(String id) => '$recordPrefix$id';

  /// Where the records live.
  final PrefsStore prefs;

  final List<String> _ids = [];
  Future<void> _tail = Future<void>.value();

  // False when the index could not be read or rebuilt: writing it would
  // drop the ids it already holds.
  bool _indexWritable = true;

  /// Every id in the index, in the order saved, including ids whose
  /// records [load] skipped.
  List<String> get ids => List.unmodifiable(_ids);

  /// Completes once every write queued so far has finished.
  Future<void> get idle => _tail;

  /// Reads the index and every record it lists, newest [SavedDungeon.updated]
  /// first. Records that are missing or do not decode are skipped (and
  /// logged); their ids stay in [ids]. A missing or unreadable index is
  /// rebuilt from the record keys. If even those cannot be listed, the
  /// index is left alone for the rest of the run (records are still
  /// written) so it never loses ids. Never throws: an unreadable store
  /// gives an empty list.
  Future<List<SavedDungeon>> load() async {
    _ids.clear();
    _indexWritable = true;
    try {
      final text = await prefs.getString(indexKey);
      if (text == null) {
        // No index: a first run, or a crash between a new entry's record
        // and the index. Pick up any records already there.
        await _recoverIds();
      } else {
        _ids.addAll(_readIndex(text));
      }
    } catch (e) {
      debugPrint('SavedDungeonStore: could not read the index ($e); '
          'rebuilding it from the saved records');
      try {
        await _recoverIds();
      } catch (e) {
        // Writing an index now would replace the old one with only the
        // new ids and orphan every record it lists, so leave it alone.
        debugPrint('SavedDungeonStore: could not list the saved records '
            '($e); the index will not be rewritten this run');
        _indexWritable = false;
        return [];
      }
    }
    final entries = <SavedDungeon>[];
    for (final id in _ids) {
      try {
        final text = await prefs.getString(keyFor(id));
        if (text == null) {
          debugPrint('SavedDungeonStore: no record for $id');
          continue;
        }
        final entry = SavedDungeon.decode(text);
        if (entry == null) continue;
        if (entry.id != id) {
          debugPrint('SavedDungeonStore: record $id names ${entry.id}');
          continue;
        }
        entries.add(entry);
      } catch (e) {
        debugPrint('SavedDungeonStore: could not read $id ($e)');
      }
    }
    sortNewestFirst(entries);
    return entries;
  }

  /// Sorts [entries] in place, newest [SavedDungeon.updated] first (ties:
  /// newest [SavedDungeon.created] first).
  static void sortNewestFirst(List<SavedDungeon> entries) =>
      entries.sort((a, b) {
        final byUpdated = b.updated.compareTo(a.updated);
        return byUpdated != 0 ? byUpdated : b.created.compareTo(a.created);
      });

  // Lists the record keys and adopts their ids, then queues a rewrite of
  // the index from them when there are any.
  Future<void> _recoverIds() async {
    final found = [
      for (final key in await prefs.keys())
        if (key.startsWith(recordPrefix) && key.length > recordPrefix.length)
          key.substring(recordPrefix.length),
    ]..sort();
    _ids.addAll(found);
    if (found.isNotEmpty) {
      final index = List.of(_ids);
      _enqueue('rebuild the index', () => _writeIndex(index));
    }
  }

  static List<String> _readIndex(String? text) {
    if (text == null) return const [];
    final decoded = jsonDecode(text);
    if (decoded is! List) {
      throw const FormatException('the index is not a list');
    }
    final seen = <String>{};
    return [
      for (final id in decoded)
        if (id is String && id.isNotEmpty && seen.add(id)) id,
    ];
  }

  /// Saves [entry]: writes its record and, when its id is new, adds the id
  /// to the index and writes the index after the record. [ids] changes at
  /// once; the writes are queued. The future completes when they are done
  /// and never fails.
  Future<void> save(SavedDungeon entry) {
    final isNew = !_ids.contains(entry.id);
    if (isNew) _ids.add(entry.id);
    final text = entry.encode();
    final index = List.of(_ids);
    return _enqueue('save ${entry.id}', () async {
      await prefs.setString(keyFor(entry.id), text);
      if (isNew) await _writeIndex(index);
    });
  }

  /// Deletes the entry with [id]: drops it from the index, writes the
  /// index, then removes the record. [ids] changes at once; the writes are
  /// queued. The future completes when they are done and never fails.
  Future<void> delete(String id) {
    _ids.remove(id);
    final index = List.of(_ids);
    return _enqueue('delete $id', () async {
      await _writeIndex(index);
      await prefs.remove(keyFor(id));
    });
  }

  // [index] is the id list as it was when the write was queued, so the
  // index never lists an id whose record a later queued write has yet to
  // make. The queue keeps the last one queued as the one that stays.
  Future<void> _writeIndex(List<String> index) async {
    if (!_indexWritable) return;
    await prefs.setString(indexKey, jsonEncode(index));
  }

  Future<void> _enqueue(String what, Future<void> Function() write) {
    Future<void> run(void _) async {
      try {
        await write();
      } catch (e) {
        debugPrint('SavedDungeonStore: could not $what ($e)');
      }
    }

    return _tail = _tail.then(run);
  }
}
