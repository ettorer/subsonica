import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/offline_recent.dart';
import 'package:subsonica/services/offline_recent_store.dart';

void main() {
  test('moves the played album to the front and keeps one copy', () {
    final first = _album('a', 'One', 'Ada', DateTime.utc(2026, 1, 1));
    final second = _album('b', 'Two', 'Bea', DateTime.utc(2026, 1, 2));
    final again = _album('a', 'One', 'Ada', DateTime.utc(2026, 1, 3));
    final saved = rememberAlbum(rememberAlbum([first], second), again);
    expect(saved.map((album) => album.id), ['a', 'b']);
    expect(saved.first.playedAt, again.playedAt);
  });

  test('keeps the fifty newest albums', () {
    var saved = <OfflineRecentAlbum>[];
    for (var i = 0; i < 60; i++) {
      saved = rememberAlbum(
        saved,
        _album('id-$i', 'Album $i', 'Ada', DateTime.utc(2026, 1, 1, 0, i)),
      );
    }
    expect(saved, hasLength(offlineRecentLimit));
    expect(saved.first.id, 'id-59');
    expect(saved.last.id, 'id-10');
  });

  test('recent artists follow the albums, newest first, each name once', () {
    const albums = [
      Album(id: '2', name: 'New', artist: 'Ada'),
      Album(id: '1', name: 'Old', artist: 'Ada'),
      Album(id: '3', name: 'Other', artist: 'Bea'),
    ];
    const known = [Artist(id: 'local-artist:ada', name: 'Ada', albumCount: 4)];
    final artists = recentArtistsFrom(albums, known);
    expect(artists.map((artist) => artist.name), ['Ada', 'Bea']);
    expect(artists.first.id, 'local-artist:ada');
    expect(artists.first.albumCount, 4);
  });

  test('a new phone album id matches the saved Music folder', () {
    final saved = _album(
      'phone-album:1',
      'Delirios De Amor',
      'Alexandre Rires',
      DateTime.utc(2026, 1, 1),
      path: 'Music/Brasil/Alexandre Pires/Delirios De Amor',
    );
    final library = [
      Album(
        id: 'phone-album:99',
        name: 'Delirios De Amor',
        artist: 'Alexandre Rires',
        songs: const [
          Song(
            id: 'phone:9',
            title: 'Sissi',
            artist: 'Alexandre Rires',
            album: 'Delirios De Amor',
            path: '/storage/emulated/0/Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
          ),
        ],
      ),
    ];
    expect(matchRecentAlbum(saved, library)?.id, 'phone-album:99');
  });

  test('round-trips recent albums through the json file', () async {
    final file = File(
      '${Directory.systemTemp.path}/subsonica-recent-${DateTime.now().microsecondsSinceEpoch}.json',
    );
    final store = OfflineRecentStore(file);
    final album = _album(
      'phone-album:1',
      'Delirios De Amor',
      'Alexandre Rires',
      DateTime.utc(2026, 1, 1, 12),
      path: 'Music/Brasil/Alexandre Pires/Delirios De Amor',
    );
    await store.save([album]);
    final text = await file.readAsString();
    expect(text, contains('"version": 1'));
    expect(text, contains('Music/Brasil/Alexandre Pires/Delirios De Amor'));
    final loaded = await store.load();
    expect(loaded.single.name, 'Delirios De Amor');
    expect(loaded.single.playedAt, album.playedAt);
    await file.delete();
  });
}

OfflineRecentAlbum _album(
  String id,
  String name,
  String artist,
  DateTime playedAt, {
  String? path,
}) {
  return OfflineRecentAlbum(
    id: id,
    name: name,
    artist: artist,
    path: path,
    playedAt: playedAt,
  );
}
