import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/offline_favorite_store.dart';
import 'package:subsonica/services/offline_favorites.dart';
import 'package:subsonica/services/offline_playlist_codec.dart';

void main() {
  const savedTrack = OfflinePlaylistTrack(
    id: 'phone:11',
    title: 'Sissi',
    artist: 'Alexandre Rires',
    album: 'Delirios De Amor',
    path: 'Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
  );

  test('matches a favorite after the phone id changes', () {
    const song = Song(
      id: 'phone:99',
      title: 'Sissi',
      artist: 'Alexandre Rires',
      album: 'Delirios De Amor',
      path: '/storage/emulated/0/Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
    );
    expect(sameFavoriteTrack(savedTrack, song), isTrue);
    final kept = withFavoriteTrack(const [], song);
    expect(withoutFavoriteTrack(kept, song), isEmpty);
  });

  test('matches an album by its Music folder', () {
    const saved = OfflineFavoriteAlbum(
      id: 'phone-album:1',
      name: 'Delirios De Amor',
      artist: 'Alexandre Rires',
      path: 'Music/Brasil/Alexandre Pires/Delirios De Amor',
    );
    const song = Song(
      id: 'phone:99',
      title: 'Sissi',
      artist: 'Alexandre Rires',
      album: 'Delirios De Amor',
      albumId: 'phone-album:9',
      path: '/storage/emulated/0/Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
    );
    final library = [
      Album(
        id: 'phone-album:9',
        name: 'Delirios De Amor',
        artist: 'Alexandre Rires',
        songs: const [song],
      ),
    ];
    expect(matchFavoriteAlbum(saved, library)?.id, 'phone-album:9');
    expect(withoutFavoriteAlbum([saved], library.single), isEmpty);
  });

  test('round-trips favorites through the json file', () async {
    final file = File(
      '${Directory.systemTemp.path}/subsonica-favorites-${DateTime.now().microsecondsSinceEpoch}.json',
    );
    final store = OfflineFavoriteStore(file);
    const data = OfflineFavoritesData(
      albums: [
        OfflineFavoriteAlbum(
          id: 'phone-album:1',
          name: 'Delirios De Amor',
          artist: 'Alexandre Rires',
          path: 'Music/Brasil/Alexandre Pires/Delirios De Amor',
        ),
      ],
      tracks: [savedTrack],
    );
    await store.save(data);
    final text = await file.readAsString();
    expect(text, contains('"version": 1'));
    expect(text, contains('01-Sissi.mp3'));
    final loaded = await store.load();
    expect(loaded.albums.single.name, 'Delirios De Amor');
    expect(loaded.tracks.single.title, 'Sissi');
    await file.delete();
  });

  test('offline favorites stay off in the browser', () {
    expect(
      offlineFavoriteMode(
        web: true,
        connected: false,
        preferOffline: true,
        hasCompleted: true,
      ),
      isFalse,
    );
    expect(
      offlineFavoriteMode(
        web: false,
        connected: false,
        preferOffline: false,
        hasCompleted: true,
      ),
      isTrue,
    );
  });
}
