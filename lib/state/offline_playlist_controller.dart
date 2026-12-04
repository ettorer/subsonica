import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/library.dart';
import '../services/offline_playlist_codec.dart';
import '../services/offline_playlist_store.dart';

class OfflinePlaylistController extends ChangeNotifier {
  OfflinePlaylistController({this._store});

  OfflinePlaylistStore? _store;
  List<OfflinePlaylistData> _items = const [];
  var ready = false;

  Future<void> init() async {
    _store ??= await OfflinePlaylistStore.open();
    _items = await _store!.load();
    ready = true;
    notifyListeners();
  }

  List<Playlist> playlistsFor(Iterable<Song> library) {
    final songs = library.toList();
    return [for (final item in _items) playlistView(item, songs)];
  }

  Playlist? playlistFor(String id, Iterable<Song> library) {
    for (final item in _items) {
      if (item.id == id) return playlistView(item, library.toList());
    }
    return null;
  }

  Future<Playlist> create(String name, {List<Song> songs = const []}) async {
    final fresh = songsNotAlreadyOnTracks(songs, const []);
    final data = OfflinePlaylistData(
      id: _newId(),
      name: name.trim(),
      tracks: [for (final song in fresh) trackFromSong(song)],
    );
    _items = [..._items, data];
    await _save();
    return playlistView(data, songs);
  }

  Future<void> rename(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _items = [
      for (final item in _items)
        if (item.id == id)
          OfflinePlaylistData(id: item.id, name: trimmed, tracks: item.tracks)
        else
          item,
    ];
    await _save();
  }

  Future<void> delete(String id) async {
    _items = [
      for (final item in _items)
        if (item.id != id) item,
    ];
    await _save();
  }

  Future<List<Song>> addSongs(String id, List<Song> songs) async {
    if (songs.isEmpty) return const [];
    final next = <OfflinePlaylistData>[];
    var added = const <Song>[];
    for (final item in _items) {
      if (item.id != id) {
        next.add(item);
        continue;
      }
      final fresh = songsNotAlreadyOnTracks(songs, item.tracks);
      added = fresh;
      next.add(
        OfflinePlaylistData(
          id: item.id,
          name: item.name,
          tracks: [
            ...item.tracks,
            for (final song in fresh) trackFromSong(song),
          ],
        ),
      );
    }
    _items = next;
    if (added.isEmpty) return const [];
    await _save();
    return added;
  }

  Future<void> removeAt(String id, int index) async {
    _items = [
      for (final item in _items)
        if (item.id == id && index >= 0 && index < item.tracks.length)
          OfflinePlaylistData(
            id: item.id,
            name: item.name,
            tracks: [
              for (var i = 0; i < item.tracks.length; i++)
                if (i != index) item.tracks[i],
            ],
          )
        else
          item,
    ];
    await _save();
  }

  Future<void> _save() async {
    await _store?.save(_items);
    notifyListeners();
  }

  String _newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final salt = Random().nextInt(1 << 32);
    return 'offline-playlist:$now-$salt';
  }
}
