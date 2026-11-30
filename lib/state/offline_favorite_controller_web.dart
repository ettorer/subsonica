import 'package:flutter/foundation.dart';

import '../models/library.dart';

/// The browser build does not keep offline favorites.
class OfflineFavoriteController extends ChangeNotifier {
  var ready = false;

  Future<void> init() async {
    ready = true;
  }

  bool containsTrack(Song song) => false;

  List<Album> albumsFor(List<Album> library) => const [];

  List<Song> songsFor(List<Song> library) => const [];

  Future<void> setTrack(Song song, bool starred) async {}

  Future<void> setTracks(List<Song> songs, bool starred) async {}

  Future<void> setAlbum(Album album, List<Song> songs, bool starred) async {}
}
