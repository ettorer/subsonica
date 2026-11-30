import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/library.dart';
import '../services/continue_playlist.dart';
import '../services/settings_store.dart';
import '../services/subsonic_api.dart';
import 'downloads.dart';
import 'offline_favorites.dart';
import 'player_controller.dart';
import 'session_controller.dart';

enum ContinueMode { off, library, favorites, smart }

ContinueMode continueModeFrom(String? value) {
  return switch (value) {
    'library' => ContinueMode.library,
    'favorites' => ContinueMode.favorites,
    'smart' => ContinueMode.smart,
    _ => ContinueMode.off,
  };
}

/// Starts another queue when the current one ends and repeat is off.
class ContinueController extends ChangeNotifier {
  ContinueController(
    this._settings,
    this._player,
    this._downloads,
    this._session,
    this._offlineFavorites,
  ) {
    _player.addListener(_onPlayer);
    unawaited(_restore());
  }

  final SettingsStore _settings;
  final PlayerController _player;
  final DownloadController _downloads;
  final SessionController _session;
  final OfflineFavoriteController _offlineFavorites;

  ContinueMode _mode = ContinueMode.off;
  var _ready = false;
  var _starting = false;
  var _seenGeneration = 0;
  int? _handled;
  ContinueMode? _pendingMode;
  List<Song> _pending = const [];

  ContinueMode get mode => _mode;

  Future<void> _restore() async {
    _mode = continueModeFrom(await _settings.loadContinue());
    _ready = true;
    notifyListeners();
    _onPlayer();
  }

  Future<void> setMode(ContinueMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    _pending = const [];
    _pendingMode = null;
    notifyListeners();
    await _settings.saveContinue(mode.name);
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    final generation = _player.playGeneration;
    if (generation != _seenGeneration) {
      _seenGeneration = generation;
      if (!_starting) {
        _pending = const [];
        _pendingMode = null;
      }
    }
    if (!_ready || kIsWeb || _starting) return;
    if (_mode == ContinueMode.off) return;
    if (!_player.reachedEnd || _player.loopMode != LoopMode.off) return;
    if (_handled == generation) return;
    _handled = generation;
    unawaited(_startNext(generation));
  }

  Future<void> _startNext(int generation) async {
    final mode = _mode;
    if (mode == ContinueMode.smart && _offline) return;
    try {
      if (_pending.isEmpty || _pendingMode != mode) {
        final built = await _build(mode);
        if (_player.playGeneration != generation || _mode != mode) return;
        if (built.isEmpty) {
          _player.showMessage(_emptyMessage(mode));
          return;
        }
        _pending = mixTracks(built);
        _pendingMode = mode;
      }
      if (_mode != mode) return;
      await _playPending(generation, mode);
    } catch (_) {
      if (_player.playGeneration != generation) return;
      _player.showMessage('Something went wrong. Try again.');
    }
  }

  Future<void> _playPending(int generation, ContinueMode mode) async {
    if (_player.playGeneration != generation || _pending.isEmpty) return;
    final split = splitContinueBatch(_pending);
    _starting = true;
    try {
      await _player.playSongs(
        split.next,
        startIndex: 0,
        shuffle: false,
        queueTitle: _titleFor(mode),
      );
    } finally {
      _starting = false;
    }
    if (_player.playGeneration == generation || _mode != mode) return;
    _pending = split.rest;
    _pendingMode = mode;
  }

  bool get _offline =>
      _downloads.playFromDownloadsOnly || _session.client == null;

  String _titleFor(ContinueMode mode) {
    return switch (mode) {
      ContinueMode.library => continueLibraryTitle,
      ContinueMode.favorites => continueFavoritesTitle,
      ContinueMode.smart => continueSmartTitle,
      ContinueMode.off => continueLibraryTitle,
    };
  }

  String _emptyMessage(ContinueMode mode) {
    return switch (mode) {
      ContinueMode.favorites => 'Star tracks to continue from favorites.',
      ContinueMode.smart => 'Star tracks to build a smart playlist.',
      _ => 'There are no tracks to play.',
    };
  }

  Future<List<Song>> _build(ContinueMode mode) async {
    return switch (mode) {
      ContinueMode.off => const [],
      ContinueMode.library => _library(),
      ContinueMode.favorites => _favorites(),
      ContinueMode.smart => _smart(),
    };
  }

  Future<List<Song>> _library() async {
    final client = _session.client;
    if (!_offline && client != null) {
      return uniqueSongs(await client.getRandomSongs(size: continueBatch));
    }
    return uniqueSongs(_downloads.libraryTracks);
  }

  Future<List<Song>> _favorites() async {
    final client = _session.client;
    if (!_offline && client != null) return _onlineFavorites(client);
    return _savedFavorites();
  }

  List<Song> _savedFavorites() {
    final library = _downloads.libraryTracks;
    final songs = <Song>[
      ..._offlineFavorites.songsFor(library),
      for (final album in _offlineFavorites.albumsFor(_downloads.libraryAlbums))
        ...(album.songs.isEmpty
            ? _downloads.songsForAlbum(album.id)
            : album.songs),
    ];
    return uniqueSongs(songs);
  }

  Future<List<Song>> _onlineFavorites(SubsonicClient client) async {
    final favorites = await client.getFavorites();
    final songs = <Song>[...favorites.songs];
    for (final album in favorites.albums) {
      try {
        songs.addAll((await client.getAlbum(album.id)).songs);
      } on SubsonicException {
        continue;
      }
    }
    return uniqueSongs(songs);
  }

  Future<List<Song>> _smart() async {
    final client = _session.client;
    if (client == null) return const [];
    final seeds = await _smartSeeds(client);
    if (seeds.isEmpty) return const [];
    final count = similarsPerFavorite(seeds.length);
    var songs = await _similar(client, seeds, count);
    final retry = similarRetryCount(seeds.length, count, songs.length);
    if (retry != count) songs = await _similar(client, seeds, retry);
    return songs;
  }

  Future<List<Song>> _smartSeeds(SubsonicClient client) async {
    final favorites = await client.getFavorites();
    final starred = uniqueSongs(favorites.songs);
    if (starred.isNotEmpty) return starred;
    final fromAlbums = <Song>[];
    for (final album in favorites.albums) {
      try {
        fromAlbums.addAll((await client.getAlbum(album.id)).songs);
      } on SubsonicException {
        continue;
      }
      if (fromAlbums.length >= 80) break;
    }
    final songs = uniqueSongs(fromAlbums);
    if (songs.length <= 80) return songs;
    return songs.sublist(0, 80);
  }

  Future<List<Song>> _similar(
    SubsonicClient client,
    List<Song> seeds,
    int count,
  ) async {
    final chosen = <String, Song>{};
    var index = 0;
    Future<void> worker() async {
      while (index < seeds.length) {
        final seed = seeds[index++];
        List<Song> similar;
        try {
          similar = await client.getSimilarSongs(seed.id, count: count);
        } catch (_) {
          continue;
        }
        for (final song in uniqueSongs(similar)) {
          if (song.id == seed.id) continue;
          chosen.putIfAbsent(song.id, () => song);
        }
      }
    }

    final width = seeds.length < 4 ? seeds.length : 4;
    await Future.wait([for (var i = 0; i < width; i++) worker()]);
    return chosen.values.toList();
  }
}
