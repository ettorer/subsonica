import '../models/library.dart';
import 'offline_playlist_codec.dart';
import 'offline_recent.dart';

class OfflineFavoriteAlbum {
  const OfflineFavoriteAlbum({
    required this.id,
    required this.name,
    required this.artist,
    this.coverArt,
    this.path,
  });

  final String id;
  final String name;
  final String artist;
  final String? coverArt;
  final String? path;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'name': name,
      'artist': artist,
      if (coverArt != null && coverArt!.isNotEmpty) 'coverArt': coverArt,
      if (path != null && path!.isNotEmpty) 'path': path,
    };
  }

  static OfflineFavoriteAlbum? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    return OfflineFavoriteAlbum(
      id: id,
      name: name,
      artist: raw['artist'] is String ? raw['artist'] as String : '',
      coverArt: raw['coverArt'] is String ? raw['coverArt'] as String : null,
      path: raw['path'] is String ? raw['path'] as String : null,
    );
  }
}

class OfflineFavoritesData {
  const OfflineFavoritesData({this.albums = const [], this.tracks = const []});

  final List<OfflineFavoriteAlbum> albums;
  final List<OfflinePlaylistTrack> tracks;
}

Map<String, Object?> encodeFavorites(OfflineFavoritesData data) {
  return {
    'version': 1,
    'albums': [for (final album in data.albums) album.toJson()],
    'tracks': [for (final track in data.tracks) track.toJson()],
  };
}

OfflineFavoritesData decodeFavorites(Object? raw) {
  if (raw is! Map) return const OfflineFavoritesData();
  final albums = raw['albums'];
  final tracks = raw['tracks'];
  return OfflineFavoritesData(
    albums: [
      if (albums is List)
        for (final album in albums) ?OfflineFavoriteAlbum.fromJson(album),
    ],
    tracks: [
      if (tracks is List)
        for (final track in tracks) ?OfflinePlaylistTrack.fromJson(track),
    ],
  );
}

bool offlineFavoriteMode({
  required bool web,
  required bool connected,
  required bool preferOffline,
  required bool hasCompleted,
}) {
  if (web) return false;
  return preferOffline || (!connected && hasCompleted);
}

bool sameFavoriteTrack(OfflinePlaylistTrack saved, Song song) {
  if (saved.id.isNotEmpty && saved.id == song.id) return true;
  final wanted = portableMusicPath(saved.path)?.toLowerCase();
  final current = portableMusicPath(song.path)?.toLowerCase();
  if (wanted != null && wanted.isNotEmpty && wanted == current) return true;
  final title = _fold(saved.title);
  if (title.isEmpty) return false;
  return title == _fold(song.title) &&
      _fold(saved.artist) == _fold(song.artist) &&
      _fold(saved.album) == _fold(song.album);
}

List<OfflinePlaylistTrack> withFavoriteTrack(
  List<OfflinePlaylistTrack> tracks,
  Song song,
) {
  return [
    trackFromSong(song),
    for (final item in tracks)
      if (!sameFavoriteTrack(item, song)) item,
  ];
}

List<OfflinePlaylistTrack> withoutFavoriteTrack(
  List<OfflinePlaylistTrack> tracks,
  Song song,
) {
  return [
    for (final item in tracks)
      if (!sameFavoriteTrack(item, song)) item,
  ];
}

OfflineFavoriteAlbum favoriteAlbumFrom(Album album) {
  return OfflineFavoriteAlbum(
    id: album.id,
    name: album.name.trim().isEmpty ? 'Unknown album' : album.name.trim(),
    artist: album.artist.trim().isEmpty
        ? 'Unknown artist'
        : album.artist.trim(),
    coverArt: album.artworkId,
    path: favoriteAlbumFolder(album),
  );
}

bool sameFavoriteAlbum(OfflineFavoriteAlbum saved, OfflineFavoriteAlbum album) {
  if (saved.id.isNotEmpty && saved.id == album.id) return true;
  final left = saved.path?.toLowerCase();
  final right = album.path?.toLowerCase();
  if (left != null && left.isNotEmpty && left == right) return true;
  return _fold(saved.name) == _fold(album.name) &&
      _fold(saved.artist) == _fold(album.artist) &&
      _fold(saved.name).isNotEmpty;
}

List<OfflineFavoriteAlbum> withFavoriteAlbum(
  List<OfflineFavoriteAlbum> albums,
  Album album,
) {
  final saved = favoriteAlbumFrom(album);
  return [
    saved,
    for (final item in albums)
      if (!sameFavoriteAlbum(item, saved)) item,
  ];
}

List<OfflineFavoriteAlbum> withoutFavoriteAlbum(
  List<OfflineFavoriteAlbum> albums,
  Album album,
) {
  final saved = favoriteAlbumFrom(album);
  return [
    for (final item in albums)
      if (!sameFavoriteAlbum(item, saved)) item,
  ];
}

Album? matchFavoriteAlbum(OfflineFavoriteAlbum saved, List<Album> library) {
  if (saved.id.isNotEmpty) {
    for (final album in library) {
      if (album.id == saved.id) return album;
    }
  }
  final wanted = saved.path?.toLowerCase();
  if (wanted != null && wanted.isNotEmpty) {
    for (final album in library) {
      final folder = favoriteAlbumFolder(album)?.toLowerCase();
      if (folder != null && folder == wanted) return album;
    }
  }
  final name = _fold(saved.name);
  if (name.isEmpty) return null;
  final artist = _fold(saved.artist);
  for (final album in library) {
    if (_fold(album.name) == name && _fold(album.artist) == artist) {
      return album;
    }
  }
  return null;
}

Album favoriteAlbumView(OfflineFavoriteAlbum saved, List<Album> library) {
  return matchFavoriteAlbum(saved, library) ??
      Album(
        id: saved.id,
        name: saved.name,
        artist: saved.artist,
        coverArt: saved.coverArt,
      );
}

String? favoriteAlbumFolder(Album album) {
  for (final song in album.songs) {
    final folder = portableAlbumFolder(song.path);
    if (folder != null) return folder;
  }
  return null;
}

String _fold(String value) => value.trim().toLowerCase();
