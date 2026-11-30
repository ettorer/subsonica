import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/continue_playlist.dart';

Song _song(String id) {
  return Song(id: id, title: id, artist: 'A', album: 'B');
}

void main() {
  test('similar counts stay in the requested range', () {
    expect(similarsPerFavorite(0), 0);
    expect(similarsPerFavorite(1), 100);
    expect(similarsPerFavorite(10), 10);
    expect(similarsPerFavorite(40), 3);
    expect(similarsPerFavorite(49), 3);
    expect(similarsPerFavorite(50), 2);
    expect(similarsPerFavorite(80), 2);
    for (var favorites = 1; favorites < 50; favorites++) {
      final count = similarsPerFavorite(favorites);
      final total = favorites * count;
      expect(count, greaterThanOrEqualTo(3));
      expect(total, inInclusiveRange(100, 150));
    }
  });

  test('a short first pass asks for more when there is room', () {
    expect(similarRetryCount(10, 10, 40), 15);
    expect(similarRetryCount(10, 10, 100), 10);
    expect(similarRetryCount(60, 2, 40), 2);
  });

  test('mixing keeps every track once', () {
    final songs = [for (var i = 0; i < 20; i++) _song('$i')];
    final mixed = mixTracks(songs, Random(1));
    expect(mixed.map((song) => song.id).toSet(), hasLength(20));
    expect(mixed.map((song) => song.id), isNot(songs.map((song) => song.id)));
  });

  test('a long list plays in batches without dropping tracks', () {
    final songs = [for (var i = 0; i < 320; i++) _song('$i')];
    final first = splitContinueBatch(songs);
    final second = splitContinueBatch(first.rest);
    expect(first.next, hasLength(150));
    expect(second.next, hasLength(150));
    expect(second.rest, hasLength(20));
    expect(
      [...first.next, ...second.next, ...second.rest].map((song) => song.id),
      songs.map((song) => song.id),
    );
  });

  test('hidden siblings and duplicate ids are left out', () {
    final songs = uniqueSongs([
      _song('a'),
      _song('a'),
      Song(
        id: 'b',
        title: 'Halo',
        artist: 'A',
        album: 'B',
        path: 'Halo-music.mp3',
      ),
      Song(id: '', title: 'Empty', artist: 'A', album: 'B'),
    ]);
    expect(songs.map((song) => song.id), ['a']);
  });
}
