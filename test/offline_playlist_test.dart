import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/services/offline_playlist_codec.dart';
import 'package:subsonica/services/offline_playlist_store.dart';

void main() {
  test('keeps the Music folder path and drops an app-private path', () {
    expect(
      portableMusicPath(
        r'/storage/emulated/0/Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
      ),
      'Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
    );
    expect(
      portableMusicPath(r'C:\Users\me\app_flutter\offline\audio\track.mp3'),
      isNull,
    );
  });

  test('matches a copied track by its Music path when the id changed', () {
    const saved = OfflinePlaylistTrack(
      id: 'phone:11',
      title: 'Sissi',
      artist: 'Alexandre Rires',
      album: 'Delirios De Amor',
      path: 'Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
    );
    final library = [
      const Song(
        id: 'phone:99',
        title: 'Sissi',
        artist: 'Alexandre Rires',
        album: 'Delirios De Amor',
        path: '/storage/emulated/0/Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
      ),
    ];
    expect(resolveTrack(saved, library).id, 'phone:99');
  });

  test('matches by title, artist, and album when the path is gone', () {
    const saved = OfflinePlaylistTrack(
      id: 'server-1',
      title: 'Halo',
      artist: 'Artist',
      album: 'Album',
    );
    final library = [
      const Song(
        id: 'local-2',
        title: 'halo',
        artist: ' artist ',
        album: 'Album',
      ),
    ];
    expect(resolveTrack(saved, library).id, 'local-2');
  });

  test('skips a track already stored by id, path, or title', () {
    const existing = [
      OfflinePlaylistTrack(
        id: 'phone:1',
        title: 'Halo',
        artist: 'Artist',
        album: 'Album',
        path: 'Music/Artist/Album/Halo.mp3',
      ),
    ];
    final incoming = [
      const Song(
        id: 'phone:1',
        title: 'Halo',
        artist: 'Artist',
        album: 'Album',
      ),
      const Song(
        id: 'phone:9',
        title: 'Other',
        artist: 'Artist',
        album: 'Album',
        path: '/storage/emulated/0/Music/Artist/Album/Halo.mp3',
      ),
      const Song(
        id: 'phone:3',
        title: 'halo',
        artist: ' artist ',
        album: 'Album',
      ),
      const Song(
        id: 'phone:4',
        title: 'Live',
        artist: 'Artist',
        album: 'Album',
      ),
      const Song(
        id: 'phone:4',
        title: 'Live',
        artist: 'Artist',
        album: 'Album',
      ),
    ];
    expect(songsNotAlreadyOnTracks(incoming, existing).map((song) => song.id), [
      'phone:4',
    ]);
  });

  test('round-trips playlists through the json file', () async {
    final file = File(
      '${Directory.systemTemp.path}/subsonica-playlists-${DateTime.now().microsecondsSinceEpoch}.json',
    );
    final store = OfflinePlaylistStore(file);
    const playlist = OfflinePlaylistData(
      id: 'offline-playlist:1',
      name: 'Sunday',
      tracks: [
        OfflinePlaylistTrack(
          id: 'phone:1',
          title: 'Sissi',
          artist: 'Alexandre Rires',
          album: 'Delirios De Amor',
          path: 'Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3',
          duration: 180,
        ),
      ],
    );
    await store.save([playlist]);
    final text = await file.readAsString();
    expect(text, contains('"version": 1'));
    expect(
      text,
      contains('Music/Brasil/Alexandre Pires/Delirios De Amor/01-Sissi.mp3'),
    );
    final loaded = await store.load();
    expect(loaded.single.name, 'Sunday');
    expect(loaded.single.tracks.single.title, 'Sissi');
    await file.delete();
  });
}
