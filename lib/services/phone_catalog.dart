import '../models/library.dart';
import '../util/music_only.dart';

class PhoneTrack {
  const PhoneTrack({
    required this.song,
    required this.playUri,
    this.lyricsJson,
  });

  final Song song;
  final String playUri;
  final String? lyricsJson;
}

List<Album> albumsFromPhoneTracks(Iterable<PhoneTrack> tracks) {
  final grouped = <String, List<Song>>{};
  for (final item in tracks) {
    final song = item.song;
    if (isHiddenTrackPath(song.path)) continue;
    final albumId = song.albumId;
    if (albumId == null || albumId.isEmpty) continue;
    grouped.putIfAbsent(albumId, () => []).add(song);
  }
  final albums = <Album>[];
  for (final songs in grouped.values) {
    songs.sort((a, b) {
      final disc = (a.disc ?? 1).compareTo(b.disc ?? 1);
      if (disc != 0) return disc;
      return (a.track ?? 0).compareTo(b.track ?? 0);
    });
    final song = songs.first;
    albums.add(
      Album(
        id: song.albumId!,
        name: song.album.isEmpty ? 'Unknown album' : song.album,
        artist: song.artist,
        coverArt: song.coverArt ?? song.albumId,
        songCount: songs.length,
        songs: songs,
      ),
    );
  }
  albums.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return albums;
}

/// Counts a visible album once its cover and every file have been read.
class AlbumImportCount {
  AlbumImportCount(Iterable<String> visibleAlbumIds)
    : _visible = visibleAlbumIds.toSet();

  final Set<String> _visible;
  final Map<String, int> _filesLeft = {};
  final Set<String> _covers = {};
  final Set<String> _lyrics = {};
  final Set<String> _counted = {};
  var albums = 0;

  void addFile(String? albumId) {
    final id = _id(albumId);
    if (id == null) return;
    _filesLeft[id] = (_filesLeft[id] ?? 0) + 1;
  }

  void seal() {
    for (final id in _visible) {
      if ((_filesLeft[id] ?? 0) == 0) _lyrics.add(id);
    }
  }

  bool fileRead(String? albumId) {
    final id = _id(albumId);
    if (id == null) return false;
    final left = (_filesLeft[id] ?? 0) - 1;
    _filesLeft[id] = left < 0 ? 0 : left;
    if (left <= 0) _lyrics.add(id);
    return _bump(id);
  }

  bool coverRead(String? albumId) {
    final id = _id(albumId);
    if (id == null) return false;
    _covers.add(id);
    return _bump(id);
  }

  bool _bump(String id) {
    if (!_visible.contains(id) || _counted.contains(id)) return false;
    if (!_covers.contains(id) || !_lyrics.contains(id)) return false;
    _counted.add(id);
    albums++;
    return true;
  }

  String? _id(String? albumId) {
    final id = albumId?.trim() ?? '';
    if (id.isEmpty) return null;
    return id;
  }
}

List<Song> visiblePhoneTracks(Iterable<PhoneTrack> tracks) {
  final songs = [
    for (final item in tracks)
      if (!isHiddenTrackPath(item.song.path)) item.song,
  ];
  songs.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return songs;
}
