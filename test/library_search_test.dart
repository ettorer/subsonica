import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/library_search.dart';

void main() {
  test('each library tab asks search3 for one result type', () {
    expect(countsFor(LibrarySearch.albums).artists, 0);
    expect(countsFor(LibrarySearch.albums).songs, 0);
    expect(countsFor(LibrarySearch.albums).albums, greaterThan(0));

    expect(countsFor(LibrarySearch.tracks).artists, 0);
    expect(countsFor(LibrarySearch.tracks).albums, 0);
    expect(countsFor(LibrarySearch.tracks).songs, 200);

    expect(countsFor(LibrarySearch.artists).albums, 0);
    expect(countsFor(LibrarySearch.artists).songs, 0);
    expect(countsFor(LibrarySearch.artists).artists, greaterThan(0));
  });

  test('artist search keeps people who have an album', () {
    final kept = artistsWithAlbums([
      const Artist(id: '1', name: 'Porcupine Tree', albumCount: 14),
      const Artist(id: '2', name: 'A composer', albumCount: 0),
    ]);
    expect(kept.map((artist) => artist.name), ['Porcupine Tree']);
  });
}
