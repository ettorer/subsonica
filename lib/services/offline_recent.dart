import '../models/library.dart';
import 'offline_playlist_codec.dart';

/// Albums kept for the offline home. The web home asks the server for 50
/// recent albums and shows 24, so the phone keeps the same depth.
const offlineRecentLimit = 50;

class OfflineRecentAlbum {
  const OfflineRecentAlbum({
    required this.id,
    required this.name,
    required this.artist,
    this.artistId,
    this.coverArt,
    this.path,
    required this.playedAt,
  });

  final String id;
  final String name;
  final String artist;
  final String? artistId;
  final String? coverArt;
  final String? path;
  final DateTime playedAt;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'name': name,
      'artist': artist,
      if (artistId != null && artistId!.isNotEmpty) 'artistId': artistId,
      if (coverArt != null && coverArt!.isNotEmpty) 'coverArt': coverArt,
      if (path != null && path!.isNotEmpty) 'path': path,
      'playedAt': playedAt.toUtc().toIso8601String(),
    };
  }

  static OfflineRecentAlbum? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final played = raw['playedAt'];
    if (name is! String || name.isEmpty || played is! String) return null;
    final at = DateTime.tryParse(played);
    if (at == null) return null;
    return OfflineRecentAlbum(
      id: raw['id'] is String ? raw['id'] as String : '',
      name: name,
      artist: raw['artist'] is String ? raw['artist'] as String : '',
      artistId: raw['artistId'] is String ? raw['artistId'] as String : null,
      coverArt: raw['coverArt'] is String ? raw['coverArt'] as String : null,
      path: raw['path'] is String ? raw['path'] as String : null,
      playedAt: at.toUtc(),
    );
  }
}

Map<String, Object?> encodeRecent(List<OfflineRecentAlbum> albums) {
  return {
    'version': 1,
    'albums': [for (final album in albums) album.toJson()],
  };
}

List<OfflineRecentAlbum> decodeRecent(Object? raw) {
  if (raw is! Map) return const [];
  final albums = raw['albums'];
  if (albums is! List) return const [];
  final parsed = [
    for (final album in albums) ?OfflineRecentAlbum.fromJson(album),
  ];
  parsed.sort((a, b) => b.playedAt.compareTo(a.playedAt));
  if (parsed.length <= offlineRecentLimit) return parsed;
  return parsed.sublist(0, offlineRecentLimit);
}

/// Folder under Music that holds the track, used to recognise the album
/// after a scan gives it a new id.
String? portableAlbumFolder(String? path) {
  final file = portableMusicPath(path);
  if (file == null) return null;
  final slash = file.lastIndexOf('/');
  if (slash <= 0) return null;
  return file.substring(0, slash);
}

OfflineRecentAlbum? recentFromSong(Song song, {DateTime? playedAt}) {
  final name = song.album.trim();
  final id = song.albumId?.trim() ?? '';
  if (name.isEmpty && id.isEmpty) return null;
  return OfflineRecentAlbum(
    id: id,
    name: name.isEmpty ? 'Unknown album' : name,
    artist: song.artist.trim().isEmpty ? 'Unknown artist' : song.artist.trim(),
    artistId: song.artistId,
    coverArt: song.artworkId,
    path: portableAlbumFolder(song.path),
    playedAt: (playedAt ?? DateTime.now()).toUtc(),
  );
}

bool sameRecentAlbum(OfflineRecentAlbum a, OfflineRecentAlbum b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  final left = a.path?.toLowerCase();
  final right = b.path?.toLowerCase();
  if (left != null && left.isNotEmpty && left == right) return true;
  if (a.id.isNotEmpty && b.id.isNotEmpty) return false;
  return _fold(a.name) == _fold(b.name) &&
      _fold(a.artist) == _fold(b.artist) &&
      _fold(a.name).isNotEmpty;
}

List<OfflineRecentAlbum> rememberAlbum(
  List<OfflineRecentAlbum> albums,
  OfflineRecentAlbum album,
) {
  final next = [
    album,
    for (final item in albums)
      if (!sameRecentAlbum(item, album)) item,
  ];
  if (next.length <= offlineRecentLimit) return next;
  return next.sublist(0, offlineRecentLimit);
}

Album? matchRecentAlbum(OfflineRecentAlbum saved, List<Album> library) {
  if (saved.id.isNotEmpty) {
    for (final album in library) {
      if (album.id == saved.id) return album;
    }
  }
  final wanted = saved.path?.toLowerCase();
  if (wanted != null && wanted.isNotEmpty) {
    for (final album in library) {
      final folder = _albumFolder(album);
      if (folder != null && folder.toLowerCase() == wanted) return album;
    }
  }
  if (saved.id.isNotEmpty) return null;
  final name = _fold(saved.name);
  final artist = _fold(saved.artist);
  if (name.isEmpty) return null;
  for (final album in library) {
    if (_fold(album.name) == name && _fold(album.artist) == artist) {
      return album;
    }
  }
  return null;
}

List<Album> resolveRecentAlbums(
  List<OfflineRecentAlbum> saved,
  List<Album> library,
) {
  return [
    for (final album in saved)
      matchRecentAlbum(album, library) ??
          Album(
            id: album.id.isEmpty
                ? 'offline-album:${_fold(album.artist)}/${_fold(album.name)}'
                : album.id,
            name: album.name,
            artist: album.artist,
            artistId: album.artistId,
            coverArt: album.coverArt,
          ),
  ];
}

/// Artists of the recent albums, newest first, each name once. This is the
/// same order the web home builds, using the people saved on this phone
/// when one of them matches.
List<Artist> recentArtistsFrom(List<Album> albums, List<Artist> known) {
  final byId = {for (final artist in known) artist.id: artist};
  final byName = {
    for (final artist in known) artist.name.trim().toLowerCase(): artist,
  };
  final seen = <String>{};
  final artists = <Artist>[];
  for (final album in albums) {
    final name = album.artist.trim().isEmpty
        ? 'Unknown artist'
        : album.artist.trim();
    final key = name.toLowerCase();
    if (!seen.add(key)) continue;
    final localId = 'local-artist:$key';
    final listed = byId[album.artistId] ?? byId[localId] ?? byName[key];
    artists.add(
      Artist(
        id: listed?.id ?? album.artistId ?? localId,
        name: listed?.name ?? name,
        albumCount: listed?.albumCount ?? 0,
        coverArt: listed?.coverArt ?? album.artworkId,
        albums: listed?.albums ?? const [],
      ),
    );
  }
  return artists;
}

String? _albumFolder(Album album) {
  for (final song in album.songs) {
    final folder = portableAlbumFolder(song.path);
    if (folder != null) return folder;
  }
  return null;
}

String _fold(String value) => value.trim().toLowerCase();
