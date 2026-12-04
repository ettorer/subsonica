import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/playlist_songs.dart';

void main() {
  const halo = Song(id: '1', title: 'Halo', artist: 'A', album: 'B');
  const live = Song(id: '2', title: 'Live', artist: 'A', album: 'B');

  test('skips ids already on the playlist and repeats in the same add', () {
    final fresh = songsNotAlreadyIn([halo, halo, live], [halo]);
    expect(fresh.map((song) => song.id), ['2']);
  });

  test('keeps every new id', () {
    expect(songsNotAlreadyIn([halo, live], const []).map((song) => song.id), [
      '1',
      '2',
    ]);
  });
}
