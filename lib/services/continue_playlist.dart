import 'dart:math';

import '../models/library.dart';
import '../util/music_only.dart';

const continueLibraryTitle = 'Continue library';
const continueFavoritesTitle = 'Continue favorites';
const continueSmartTitle = 'Smart playlist';

/// How many songs one continuation queue loads before the rest waits.
const continueBatch = 150;

/// Similar tracks to request for each favorite.
///
/// Fifty or more favorites ask for two. Fewer than fifty ask for at least
/// three, enough for 100 songs and at most 150.
int similarsPerFavorite(int favorites) {
  if (favorites <= 0) return 0;
  if (favorites >= 50) return 2;
  var count = (100 + favorites - 1) ~/ favorites;
  if (count < 3) count = 3;
  while (favorites * count > 150 && count > 3) {
    count--;
  }
  return count;
}

/// A higher request when the first pass returned fewer than 100 songs.
int similarRetryCount(int favorites, int first, int gathered) {
  if (favorites <= 0 || favorites >= 50 || gathered >= 100) return first;
  final room = 150 ~/ favorites;
  if (room <= first) return first;
  return room;
}

/// One copy of each visible track, first occurrence kept.
List<Song> uniqueSongs(Iterable<Song> songs) {
  final chosen = <String, Song>{};
  for (final song in withoutMusicOnly(songs)) {
    if (song.id.isEmpty) continue;
    chosen.putIfAbsent(song.id, () => song);
  }
  return chosen.values.toList();
}

/// A new order of the same tracks. Each track stays in the list once.
List<Song> mixTracks(List<Song> songs, [Random? random]) {
  final copy = List<Song>.of(songs);
  final rng = random ?? Random();
  for (var i = copy.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final swap = copy[i];
    copy[i] = copy[j];
    copy[j] = swap;
  }
  return copy;
}

({List<Song> next, List<Song> rest}) splitContinueBatch(List<Song> songs) {
  if (songs.length <= continueBatch) {
    return (next: List<Song>.of(songs), rest: const <Song>[]);
  }
  return (
    next: songs.sublist(0, continueBatch),
    rest: songs.sublist(continueBatch),
  );
}
