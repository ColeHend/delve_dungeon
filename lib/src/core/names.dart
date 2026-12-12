import 'rng.dart';

const _places = [
  'Crypt',
  'Vaults',
  'Halls',
  'Warrens',
  'Barrow',
  'Sepulcher',
  'Catacombs',
  'Undercroft',
  'Sanctum',
  'Cisterns',
];

const _owners = [
  'the Ash Warden',
  'the Drowned King',
  'Hollow Saints',
  'the Ember Choir',
  'the Pale Hound',
  'Broken Oaths',
  'the Last Lantern',
  'the Silt Mother',
  'the Weeping Bell',
  'the Ninth Gate',
];

/// A name for the dungeon, picked by its seed, e.g. "Undercroft of the
/// Weeping Bell". Same seed, same name.
String dungeonName(int seed) {
  final r = Mulberry32((seed ^ 0xBEEF) & 0xFFFFFFFF);
  final place = _places[(r.next() * _places.length).floor()];
  final owner = _owners[(r.next() * _owners.length).floor()];
  return '$place of $owner';
}
