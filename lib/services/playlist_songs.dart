import '../models/library.dart';

/// Songs from [incoming] whose id is not already in [existing], keeping
/// the first copy when [incoming] repeats an id.
List<Song> songsNotAlreadyIn(List<Song> incoming, Iterable<Song> existing) {
  final seen = <String>{
    for (final song in existing)
      if (song.id.isNotEmpty) song.id,
  };
  final kept = <Song>[];
  for (final song in incoming) {
    if (song.id.isEmpty || !seen.add(song.id)) continue;
    kept.add(song);
  }
  return kept;
}
