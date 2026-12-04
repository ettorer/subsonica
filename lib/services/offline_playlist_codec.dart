import '../models/library.dart';

class OfflinePlaylistTrack {
  const OfflinePlaylistTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.albumId,
    this.path,
    this.coverArt,
    this.duration = 0,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final String? albumId;
  final String? path;
  final String? coverArt;
  final int duration;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      if (albumId != null && albumId!.isNotEmpty) 'albumId': albumId,
      if (path != null && path!.isNotEmpty) 'path': path,
      if (coverArt != null && coverArt!.isNotEmpty) 'coverArt': coverArt,
      'duration': duration,
    };
  }

  static OfflinePlaylistTrack? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    return OfflinePlaylistTrack(
      id: id,
      title: title,
      artist: raw['artist'] is String ? raw['artist'] as String : '',
      album: raw['album'] is String ? raw['album'] as String : '',
      albumId: raw['albumId'] is String ? raw['albumId'] as String : null,
      path: raw['path'] is String ? raw['path'] as String : null,
      coverArt: raw['coverArt'] is String ? raw['coverArt'] as String : null,
      duration: raw['duration'] is num ? (raw['duration'] as num).toInt() : 0,
    );
  }
}

class OfflinePlaylistData {
  const OfflinePlaylistData({
    required this.id,
    required this.name,
    required this.tracks,
  });

  final String id;
  final String name;
  final List<OfflinePlaylistTrack> tracks;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'name': name,
      'tracks': [for (final track in tracks) track.toJson()],
    };
  }

  static OfflinePlaylistData? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final tracks = raw['tracks'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    if (tracks is! List) return null;
    return OfflinePlaylistData(
      id: id,
      name: name,
      tracks: [
        for (final track in tracks) ?OfflinePlaylistTrack.fromJson(track),
      ],
    );
  }
}

Map<String, Object?> encodePlaylists(List<OfflinePlaylistData> playlists) {
  return {
    'version': 1,
    'playlists': [for (final playlist in playlists) playlist.toJson()],
  };
}

List<OfflinePlaylistData> decodePlaylists(Object? raw) {
  if (raw is! Map) return const [];
  final playlists = raw['playlists'];
  if (playlists is! List) return const [];
  return [
    for (final playlist in playlists) ?OfflinePlaylistData.fromJson(playlist),
  ];
}

/// Path from the Music folder downward, so a copied file can match on
/// another phone. App-private download paths are left out.
String? portableMusicPath(String? path) {
  if (path == null) return null;
  final normalized = path.replaceAll('\\', '/').trim();
  if (normalized.isEmpty) return null;
  final lower = normalized.toLowerCase();
  const marker = '/music/';
  final index = lower.lastIndexOf(marker);
  if (index >= 0) return normalized.substring(index + 1);
  if (lower.startsWith('music/')) return normalized;
  return null;
}

/// Drops songs already stored, and a repeated song inside [incoming].
/// A match is the same id, the same Music-folder path, or the same
/// title, artist, and album.
List<Song> songsNotAlreadyOnTracks(
  List<Song> incoming,
  List<OfflinePlaylistTrack> existing,
) {
  final tracks = [...existing];
  final kept = <Song>[];
  for (final song in incoming) {
    if (song.id.isEmpty) continue;
    if (tracks.any((track) => _sameTrack(track, song))) continue;
    tracks.add(trackFromSong(song));
    kept.add(song);
  }
  return kept;
}

bool _sameTrack(OfflinePlaylistTrack track, Song song) {
  if (track.id == song.id) return true;
  final wanted = portableMusicPath(track.path);
  final path = portableMusicPath(song.path);
  if (wanted != null &&
      path != null &&
      wanted.toLowerCase() == path.toLowerCase()) {
    return true;
  }
  final title = _fold(track.title);
  if (title.isEmpty || _fold(song.title) != title) return false;
  return _fold(song.artist) == _fold(track.artist) &&
      _fold(song.album) == _fold(track.album);
}

OfflinePlaylistTrack trackFromSong(Song song) {
  return OfflinePlaylistTrack(
    id: song.id,
    title: song.title,
    artist: song.artist,
    album: song.album,
    albumId: song.albumId,
    path: portableMusicPath(song.path),
    coverArt: song.artworkId,
    duration: song.duration,
  );
}

Song resolveTrack(OfflinePlaylistTrack track, List<Song> library) {
  return _match(track, library) ??
      Song(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        albumId: track.albumId,
        coverArt: track.coverArt,
        duration: track.duration,
        path: track.path,
      );
}

Song? _match(OfflinePlaylistTrack track, List<Song> library) {
  for (final song in library) {
    if (song.id == track.id) return song;
  }
  final wanted = portableMusicPath(track.path);
  if (wanted != null) {
    final key = wanted.toLowerCase();
    for (final song in library) {
      final path = portableMusicPath(song.path);
      if (path != null && path.toLowerCase() == key) return song;
    }
  }
  final title = _fold(track.title);
  if (title.isEmpty) return null;
  final artist = _fold(track.artist);
  final album = _fold(track.album);
  for (final song in library) {
    if (_fold(song.title) == title &&
        _fold(song.artist) == artist &&
        _fold(song.album) == album) {
      return song;
    }
  }
  return null;
}

String _fold(String value) => value.trim().toLowerCase();

Playlist playlistView(OfflinePlaylistData data, List<Song> library) {
  final songs = [for (final track in data.tracks) resolveTrack(track, library)];
  String? cover;
  for (final song in songs) {
    final art = song.artworkId;
    if (art != null && art.isNotEmpty) {
      cover = art;
      break;
    }
  }
  return Playlist(
    id: data.id,
    name: data.name,
    coverArt: cover,
    songCount: songs.length,
    songs: songs,
  );
}
