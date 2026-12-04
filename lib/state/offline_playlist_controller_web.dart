import 'package:flutter/foundation.dart';

import '../models/library.dart';

/// The browser build does not keep offline playlists.
class OfflinePlaylistController extends ChangeNotifier {
  var ready = false;

  Future<void> init() async {
    ready = true;
  }

  List<Playlist> playlistsFor(Iterable<Song> library) => const [];

  Playlist? playlistFor(String id, Iterable<Song> library) => null;

  Future<Playlist> create(String name, {List<Song> songs = const []}) async {
    return Playlist(id: 'offline-playlist:web', name: name, songs: songs);
  }

  Future<void> rename(String id, String name) async {}

  Future<void> delete(String id) async {}

  Future<List<Song>> addSongs(String id, List<Song> songs) async => const [];

  Future<void> removeAt(String id, int index) async {}
}
