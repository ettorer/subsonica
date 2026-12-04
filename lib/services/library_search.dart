import '../models/library.dart';

/// Which library tab the search box is filtering.
enum LibrarySearch { mixed, albums, tracks, artists }

class LibrarySearchCounts {
  const LibrarySearchCounts({
    required this.artists,
    required this.albums,
    required this.songs,
  });

  final int artists;
  final int albums;
  final int songs;
}

/// `search3` skips a result type when its count is 0.
LibrarySearchCounts countsFor(LibrarySearch scope) {
  return switch (scope) {
    LibrarySearch.mixed => const LibrarySearchCounts(
      artists: 20,
      albums: 30,
      songs: 40,
    ),
    LibrarySearch.albums => const LibrarySearchCounts(
      artists: 0,
      albums: 100,
      songs: 0,
    ),
    LibrarySearch.tracks => const LibrarySearchCounts(
      artists: 0,
      albums: 0,
      songs: 200,
    ),
    LibrarySearch.artists => const LibrarySearchCounts(
      artists: 100,
      albums: 0,
      songs: 0,
    ),
  };
}

/// Artists the server says have at least one album in the library.
List<Artist> artistsWithAlbums(Iterable<Artist> artists) {
  return [
    for (final artist in artists)
      if (artist.albumCount > 0) artist,
  ];
}
