import 'package:flutter/foundation.dart';

import '../models/library.dart';
import '../services/offline_favorite_store.dart';
import '../services/offline_favorites.dart';
import '../services/offline_playlist_codec.dart';

class OfflineFavoriteController extends ChangeNotifier {
  OfflineFavoriteController({this._store});

  OfflineFavoriteStore? _store;
  List<OfflineFavoriteAlbum> _albums = const [];
  List<OfflinePlaylistTrack> _tracks = const [];
  var ready = false;

  Future<void> init() async {
    _store ??= await OfflineFavoriteStore.open();
    final data = await _store!.load();
    _albums = data.albums;
    _tracks = data.tracks;
    ready = true;
    notifyListeners();
  }

  bool containsTrack(Song song) {
    for (final item in _tracks) {
      if (sameFavoriteTrack(item, song)) return true;
    }
    return false;
  }

  List<Album> albumsFor(List<Album> library) {
    return [for (final album in _albums) favoriteAlbumView(album, library)];
  }

  List<Song> songsFor(List<Song> library) {
    return [for (final track in _tracks) resolveTrack(track, library)];
  }

  Future<void> setTrack(Song song, bool starred) async {
    _tracks = starred
        ? withFavoriteTrack(_tracks, song)
        : withoutFavoriteTrack(_tracks, song);
    await _save();
  }

  Future<void> setTracks(List<Song> songs, bool starred) async {
    var tracks = _tracks;
    for (final song in songs) {
      tracks = starred
          ? withFavoriteTrack(tracks, song)
          : withoutFavoriteTrack(tracks, song);
    }
    _tracks = tracks;
    await _save();
  }

  Future<void> setAlbum(Album album, List<Song> songs, bool starred) async {
    _albums = starred
        ? withFavoriteAlbum(_albums, album)
        : withoutFavoriteAlbum(_albums, album);
    var tracks = _tracks;
    for (final song in songs) {
      tracks = starred
          ? withFavoriteTrack(tracks, song)
          : withoutFavoriteTrack(tracks, song);
    }
    _tracks = tracks;
    await _save();
  }

  Future<void> _save() async {
    await _store?.save(OfflineFavoritesData(albums: _albums, tracks: _tracks));
    notifyListeners();
  }
}
