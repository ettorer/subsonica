import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/library.dart';
import '../services/local_artists.dart';
import '../services/offline_recent.dart';
import '../services/offline_recent_store.dart';

class OfflineRecentController extends ChangeNotifier {
  OfflineRecentController({this._store});

  OfflineRecentStore? _store;
  List<OfflineRecentAlbum> _albums = const [];
  final List<OfflineRecentAlbum> _pending = [];
  var ready = false;

  Future<void> init() async {
    _store ??= await OfflineRecentStore.open();
    _albums = await _store!.load();
    for (final album in _pending) {
      _albums = rememberAlbum(_albums, album);
    }
    _pending.clear();
    ready = true;
    await _store!.save(_albums);
    notifyListeners();
  }

  List<Album> albumsFor(List<Album> library) {
    return resolveRecentAlbums(_albums, library);
  }

  List<Artist> artistsFor(List<Album> library) {
    return recentArtistsFrom(albumsFor(library), artistsFromAlbums(library));
  }

  void note(Song song) {
    if (kIsWeb) return;
    final album = recentFromSong(song);
    if (album == null) return;
    if (!ready) {
      _pending.add(album);
      return;
    }
    _albums = rememberAlbum(_albums, album);
    notifyListeners();
    unawaited(_store?.save(_albums));
  }
}
