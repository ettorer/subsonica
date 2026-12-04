import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/models/library.dart';
import 'package:subsonica/widgets/playlist_button.dart';

Playlist _playlist(String id) {
  return Playlist(id: id, name: id);
}

void main() {
  test('the last playlist is placed first so it sits under create', () {
    final ordered = playlistsWithLastFirst([
      _playlist('a'),
      _playlist('b'),
      _playlist('c'),
    ], 'c');
    expect(ordered.map((playlist) => playlist.id), ['c', 'a', 'b']);
  });

  test('an unknown or already first playlist keeps the list', () {
    final playlists = [_playlist('a'), _playlist('b')];
    expect(playlistsWithLastFirst(playlists, null), playlists);
    expect(playlistsWithLastFirst(playlists, 'a'), playlists);
    expect(playlistsWithLastFirst(playlists, 'missing'), playlists);
  });
}
