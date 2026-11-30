import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../models/library.dart';
import '../remote/lrc.dart';
import '../util/music_only.dart';
import 'id3_lyrics.dart';
import 'lyrics_client.dart';
import 'phone_catalog.dart';
import 'phone_track_names.dart';

const _phoneMusic = MethodChannel('com.subsonica.subsonica/phone_music');

class PhoneCatalogScan {
  const PhoneCatalogScan({required this.tracks, required this.covers});

  final List<PhoneTrack> tracks;
  final Map<String, Uint8List> covers;
}

/// Reads the Android music catalog. Returns null when permission is denied.
/// [onAlbums] reports how many visible albums have been imported so far.
Future<PhoneCatalogScan?> readPhoneMusic({
  void Function(int albums)? onAlbums,
}) async {
  final allowed =
      await _phoneMusic.invokeMethod<bool>('hasPermission') == true ||
      await _phoneMusic.invokeMethod<bool>('requestPermission') == true;
  if (!allowed) return null;
  final raw = await _phoneMusic.invokeMethod<List<dynamic>>('querySongs');
  final rows = <_Row>[];
  for (final song in raw ?? const []) {
    try {
      if (song is! Map) continue;
      final row = _row(Map<Object?, Object?>.from(song));
      if (row != null) rows.add(row);
    } catch (_) {
      // One unreadable catalog row does not stop the scan.
    }
  }
  final progress = AlbumImportCount([
    for (final row in rows)
      if (!isHiddenTrackPath(row.song.path)) ?row.song.albumId,
  ]);
  for (final row in rows) {
    progress.addFile(row.song.albumId);
  }
  progress.seal();
  void report(bool changed) {
    if (changed) onAlbums?.call(progress.albums);
  }

  final paths = [for (final row in rows) row.song.path ?? ''];
  final coversFuture = _covers(
    rows,
    onAlbum: (albumId) => report(progress.coverRead(albumId)),
  );
  final lyricsFuture = paths.isEmpty
      ? Future.value(const <String?>[])
      : _lyricsWithProgress(
          paths,
          (index) => report(progress.fileRead(rows[index].song.albumId)),
        );
  final covers = await coversFuture;
  final lyrics = await lyricsFuture;
  return PhoneCatalogScan(
    tracks: [
      for (var index = 0; index < rows.length; index++)
        PhoneTrack(
          song: Song(
            id: rows[index].song.id,
            title: rows[index].song.title,
            artist: rows[index].song.artist,
            album: rows[index].song.album,
            albumId: rows[index].song.albumId,
            coverArt: covers.containsKey(rows[index].coverId)
                ? rows[index].coverId
                : null,
            track: rows[index].song.track,
            disc: rows[index].song.disc,
            duration: rows[index].song.duration,
            path: rows[index].song.path,
            genre: rows[index].song.genre,
          ),
          playUri: rows[index].playUri,
          lyricsJson: lyrics[index],
        ),
    ],
    covers: covers,
  );
}

class _Row {
  const _Row({
    required this.song,
    required this.playUri,
    required this.coverId,
    required this.mediaId,
    this.albumMediaId,
    this.lyricsJson,
  });

  final Song song;
  final String playUri;
  final String coverId;
  final int mediaId;
  final int? albumMediaId;
  final String? lyricsJson;
}

_Row? _row(Map<Object?, Object?> info) {
  final data = info['path'];
  final relative = info['relativePath'];
  final display = info['displayName'];
  final path = _storedPath(
    data is String ? data : '',
    relative is String ? relative : '',
    display is String ? display : '',
  );
  if (!_musicFile(info, path)) return null;
  final albumMediaId = _int(info['albumId']);
  final names = phoneTrackNames(
    title: info['title'] is String ? info['title'] as String : null,
    album: info['album'] is String ? info['album'] as String : null,
    albumMediaId: albumMediaId,
    path: path,
    displayName: display is String ? display : '',
  );
  final artistName = info['artist'];
  final track = _int(info['track']);
  final disc = track != null && track >= 1000 ? track ~/ 1000 : null;
  final number = track == null
      ? null
      : track >= 1000
      ? track % 1000
      : track;
  final durationMs = _int(info['duration']) ?? 0;
  final mediaId = _int(info['id']);
  if (mediaId == null) return null;
  final uri = info['uri'];
  return _Row(
    mediaId: mediaId,
    albumMediaId: albumMediaId,
    playUri: uri is String && uri.isNotEmpty
        ? uri
        : 'content://media/external/audio/media/$mediaId',
    coverId: 'phone-cover:${names.albumId}',
    song: Song(
      id: 'phone:$mediaId',
      title: names.title,
      artist: _named(
        artistName is String ? artistName : null,
        'Unknown artist',
      ),
      album: names.album,
      albumId: names.albumId,
      track: number == 0 ? null : number,
      disc: disc == 0 ? null : disc,
      duration: durationMs <= 0 ? 0 : (durationMs / 1000).round(),
      path: path,
    ),
  );
}

bool _musicFile(Map<Object?, Object?> info, String path) {
  if (info['isAlarm'] == true ||
      info['isNotification'] == true ||
      info['isRingtone'] == true ||
      info['isPodcast'] == true) {
    return false;
  }
  final relative = info['relativePath'];
  final folder = relative is String
      ? relative.replaceAll('\\', '/').toLowerCase()
      : '';
  final inMusic =
      folder == 'music' ||
      folder.startsWith('music/') ||
      path.replaceAll('\\', '/').toLowerCase().contains('/music/');
  if (!inMusic) return false;
  final normalized = '$folder ${path.replaceAll('\\', '/').toLowerCase()}';
  return !normalized.contains('/ringtones/') &&
      !normalized.contains('/notifications/') &&
      !normalized.contains('/alarms/');
}

String _storedPath(String data, String relative, String displayName) {
  if (data.trim().isNotEmpty) return data;
  if (relative.trim().isEmpty || displayName.trim().isEmpty) return '';
  final folder = relative.replaceAll('\\', '/');
  final slash = folder.endsWith('/') ? folder : '$folder/';
  return '/storage/emulated/0/$slash$displayName';
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

String _named(String? value, String fallback) =>
    _namedOrNull(value) ?? fallback;

String? _namedOrNull(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  if (lower == '<unknown>' || lower == 'unknown') return null;
  return text;
}

List<String?> lyricsForPaths(List<String> paths) {
  return [for (final path in paths) _lyricsJson(path)];
}

Future<List<String?>> _lyricsWithProgress(
  List<String> paths,
  void Function(int index) onFile,
) async {
  final receive = ReceivePort();
  final errors = ReceivePort();
  final exited = ReceivePort();
  final lyrics = List<String?>.filled(paths.length, null);
  final seen = <int>{};
  final done = Completer<List<String?>>();
  final subscription = receive.listen((message) {
    if (message is! List || message.length != 2) return;
    final index = message[0];
    if (index is! int || index < 0 || index >= paths.length) return;
    if (!seen.add(index)) return;
    lyrics[index] = message[1] as String?;
    onFile(index);
    if (seen.length == paths.length && !done.isCompleted) {
      done.complete(lyrics);
    }
  });
  final failures = errors.listen((_) {
    if (!done.isCompleted) {
      done.completeError(StateError('lyrics'));
    }
  });
  final exits = exited.listen((_) {
    Future<void>(() {
      if (!done.isCompleted) {
        done.completeError(StateError('lyrics'));
      }
    });
  });
  try {
    await Isolate.spawn(
      _emitLyrics,
      <Object>[paths, receive.sendPort],
      onError: errors.sendPort,
      onExit: exited.sendPort,
    );
    return await done.future;
  } catch (_) {
    final fallback = lyricsForPaths(paths);
    for (var index = 0; index < paths.length; index++) {
      if (seen.add(index)) onFile(index);
    }
    return fallback;
  } finally {
    await subscription.cancel();
    await failures.cancel();
    await exits.cancel();
    receive.close();
    errors.close();
    exited.close();
  }
}

void _emitLyrics(List<Object> message) {
  final paths = (message[0] as List).cast<String>();
  final send = message[1] as SendPort;
  for (var index = 0; index < paths.length; index++) {
    String? json;
    try {
      json = _lyricsJson(paths[index]);
    } catch (_) {}
    send.send(<Object?>[index, json]);
  }
}

String? _lyricsJson(String path) {
  if (path.isEmpty) return null;
  final chosen = _prefer(_embedded(path), _sidecar(path));
  if (chosen == null) return null;
  return jsonEncode(
    LyricMatch(
      lrc: chosen.synced ? chosen.text : '',
      plain: chosen.synced ? '' : chosen.text,
      source: 'File',
      synced: chosen.synced,
      instrumental: false,
    ).toJson(),
  );
}

EmbeddedLyrics? _prefer(EmbeddedLyrics? embedded, EmbeddedLyrics? sidecar) {
  if (embedded != null && embedded.synced) return embedded;
  if (sidecar != null && sidecar.synced) return sidecar;
  return embedded ?? sidecar;
}

EmbeddedLyrics? _embedded(String path) {
  try {
    final bytes = _id3Bytes(path);
    if (bytes == null) return null;
    return embeddedLyrics(bytes);
  } catch (_) {
    return null;
  }
}

Uint8List? _id3Bytes(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  final handle = file.openSync();
  try {
    final header = handle.readSync(10);
    if (header.length < 10) return null;
    if (header[0] != 0x49 || header[1] != 0x44 || header[2] != 0x33) {
      return null;
    }
    final size =
        (header[6] & 0x7f) << 21 |
        (header[7] & 0x7f) << 14 |
        (header[8] & 0x7f) << 7 |
        (header[9] & 0x7f);
    final total = 10 + size;
    if (total <= 10 || total > 2 * 1024 * 1024) return null;
    handle.setPositionSync(0);
    final bytes = handle.readSync(total);
    if (bytes.length < total) return null;
    return bytes;
  } finally {
    handle.closeSync();
  }
}

EmbeddedLyrics? _sidecar(String path) {
  final dot = path.lastIndexOf('.');
  final slash = path.lastIndexOf(RegExp(r'[\\/]'));
  if (dot <= slash) return null;
  final file = File('${path.substring(0, dot)}.lrc');
  if (!file.existsSync()) return null;
  try {
    final text = file.readAsStringSync().trim();
    if (text.isEmpty) return null;
    if (parseLrc(text).isNotEmpty) {
      return EmbeddedLyrics(text: text, synced: true);
    }
    return EmbeddedLyrics(text: text, synced: false);
  } catch (_) {
    return null;
  }
}

Future<Map<String, Uint8List>> _covers(
  List<_Row> rows, {
  void Function(String albumId)? onAlbum,
}) async {
  final covers = <String, Uint8List>{};
  final seen = <String>{};
  for (final row in rows) {
    if (!seen.add(row.coverId)) continue;
    try {
      final bytes = await _phoneMusic.invokeMethod<Uint8List>('artwork', {
        'id': row.mediaId,
        'albumId': row.albumMediaId,
      });
      if (bytes != null && bytes.isNotEmpty) covers[row.coverId] = bytes;
    } catch (_) {
      // A missing picture still leaves the track in the catalog.
    }
    final albumId = row.song.albumId;
    if (albumId != null) onAlbum?.call(albumId);
  }
  return covers;
}
