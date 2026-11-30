import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../models/library.dart';
import '../services/subsonic_api.dart';
import '../state/downloads.dart';
import '../state/favorite_updates.dart';
import '../state/offline_favorites.dart';
import '../state/offline_playlists.dart';
import '../state/offline_recent.dart';
import '../state/player_controller.dart';
import '../state/playlist_updates.dart';
import '../state/session_controller.dart';
import '../theme/app_colors.dart';
import '../util/album_letter_scan.dart';
import '../util/format.dart';
import '../util/library_letter.dart';
import '../util/web_home_layout.dart';
import '../widgets/album_card.dart';
import '../widgets/cover_image.dart';
import 'artist_screen.dart';
import 'collection_screen.dart';

class WebHome extends StatefulWidget {
  const WebHome({
    super.key,
    this.active = false,
    this.shownTick = 0,
    this.offline = false,
  });

  final bool active;
  final int shownTick;

  /// Phone library saved on the device. The web home never sets this.
  final bool offline;

  @override
  State<WebHome> createState() => _WebHomeState();
}

class _WebHomeState extends State<WebHome> {
  static const _albumPage = 200;

  /// Recently played albums asked from the server. The extra ones only feed
  /// the recent artists row, so it fills up without a second call.
  static const _recentFetch = 50;

  /// Albums shown in the recent albums row.
  static const _recentShown = 24;

  final _recent = <Album>[];
  final _recentArtists = <Artist>[];
  final _favorites = <Song>[];
  final _suggested = <Song>[];
  final _playlists = <Playlist>[];
  final _albums = <Album>[];
  final _artists = <Artist>[];
  var _albumScan = AlbumLetterScan();

  var _recentLoading = true;
  var _favoritesLoading = true;
  var _suggestedLoading = false;
  var _playlistsLoading = true;
  var _albumsLoading = false;
  var _artistsLoading = true;
  String? _recentError;
  String? _favoritesError;
  String? _suggestedError;
  String? _playlistsError;
  String? _albumsError;
  String? _artistsError;
  String? _albumLetter;
  String? _artistLetter;
  var _albumRequest = 0;
  var _recentRequest = 0;
  var _suggestedRequest = 0;
  var _seenFavorites = 0;
  var _seenPlaylists = 0;
  var _seenTrackChoice = 0;

  bool get _phoneOffline => !kIsWeb && widget.offline;

  @override
  void initState() {
    super.initState();
    if (_phoneOffline) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void didUpdateWidget(WebHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_phoneOffline) return;
    final shownAgain =
        widget.active &&
        (!oldWidget.active || widget.shownTick != oldWidget.shownTick);
    if (shownAgain) _loadRecent();
  }

  Future<void> _loadAll() async {
    if (_phoneOffline) return;
    final albumLetter = _albumLetter;
    final artistLetter = _artistLetter;
    _albumScan = AlbumLetterScan();
    await Future.wait([
      _loadRecent(),
      _loadFavorites(),
      _loadPlaylists(),
      _loadArtists(artistLetter),
      albumLetter == null ? _loadFirstAlbums() : _searchAlbums(albumLetter),
    ]);
  }

  Future<void> _loadRecent() async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    final request = ++_recentRequest;
    setState(() {
      _recentLoading = _recent.isEmpty;
      _recentError = null;
    });
    try {
      final page = await client.getRecentAlbums(offset: 0, size: _recentFetch);
      if (!mounted || request != _recentRequest) return;
      setState(() {
        _recent
          ..clear()
          ..addAll(page);
        _recentLoading = false;
        _deriveRecentArtists();
      });
    } catch (error) {
      if (!mounted || request != _recentRequest) return;
      setState(() {
        _recentError = describeError(error);
        _recentLoading = false;
      });
    }
  }

  Future<void> _loadFavorites() async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    setState(() {
      _favoritesLoading = _favorites.isEmpty;
      _favoritesError = null;
    });
    try {
      final favorites = await client.getFavorites();
      if (!mounted) return;
      setState(() {
        _favorites
          ..clear()
          ..addAll(favorites.songs);
        _favoritesLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _favoritesError = describeError(error);
        _favoritesLoading = false;
      });
    }
  }

  Future<void> _loadPlaylists() async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    setState(() {
      _playlistsLoading = _playlists.isEmpty;
      _playlistsError = null;
    });
    try {
      final playlists = await client.getPlaylists();
      if (!mounted) return;
      setState(() {
        _playlists
          ..clear()
          ..addAll(playlists);
        _playlistsLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playlistsError = describeError(error);
        _playlistsLoading = false;
      });
    }
  }

  Future<void> _loadSuggested(Song? song) async {
    final client = context.read<SessionController>().client;
    final request = ++_suggestedRequest;
    if (song == null || client == null) {
      if (!mounted) return;
      setState(() {
        _suggested.clear();
        _suggestedLoading = false;
        _suggestedError = null;
      });
      return;
    }
    setState(() {
      _suggestedLoading = true;
      _suggestedError = null;
    });
    try {
      final songs = await client.getSimilarSongs(song.id);
      if (!mounted || request != _suggestedRequest) return;
      setState(() {
        _suggested
          ..clear()
          ..addAll(songs.where((item) => item.id != song.id));
        _suggestedLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _suggestedRequest) return;
      setState(() {
        _suggestedError = describeError(error);
        _suggestedLoading = false;
      });
    }
  }

  Future<void> _loadFirstAlbums() async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    final request = ++_albumRequest;
    setState(() {
      _albumsLoading = true;
      _albumsError = null;
    });
    try {
      final page = await client.getAlbums(offset: 0, size: _albumPage);
      if (!mounted || request != _albumRequest) return;
      _albumScan.add(page, pageSize: _albumPage);
      final letter = page.isEmpty
          ? libraryAlphabet.first
          : libraryLetter(page.first.name);
      await _searchAlbums(letter, request: request);
    } catch (error) {
      if (!mounted || request != _albumRequest) return;
      setState(() {
        _albumsError = describeError(error);
        _albumsLoading = false;
      });
    }
  }

  Future<void> _searchAlbums(String letter, {int? request}) async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    final ticket = request ?? ++_albumRequest;
    setState(() {
      _albumLetter = letter;
      _albumsLoading = true;
      _albumsError = null;
    });
    try {
      var guard = 0;
      while (mounted &&
          ticket == _albumRequest &&
          !_albumScan.covers(letter) &&
          guard < 50) {
        guard++;
        final page = await client.getAlbums(
          offset: _albumScan.loaded.length,
          size: _albumPage,
        );
        if (!mounted || ticket != _albumRequest) return;
        final before = _albumScan.loaded.length;
        _albumScan.add(page, pageSize: _albumPage);
        if (_albumScan.loaded.length == before) break;
      }
    } catch (error) {
      if (!mounted || ticket != _albumRequest) return;
      setState(() {
        _albumsError = describeError(error);
        _albumsLoading = false;
      });
      return;
    }
    if (!mounted || ticket != _albumRequest) return;
    setState(() {
      _albumLetter = letter;
      _albums
        ..clear()
        ..addAll(_albumScan.matching(letter));
      _albumsLoading = false;
    });
  }

  Future<void> _loadArtists(String? keepLetter) async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    setState(() {
      _artistsLoading = _artists.isEmpty;
      _artistsError = null;
    });
    try {
      final sections = await client.getArtists();
      if (!mounted) return;
      final artists = [for (final section in sections) ...section.artists];
      final letter =
          keepLetter ??
          firstLibraryLetter(artists.map((artist) => artist.name));
      setState(() {
        _artists
          ..clear()
          ..addAll(artists);
        _artistLetter = letter ?? _artistLetter;
        _artistsLoading = false;
        _deriveRecentArtists();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _artistsError = describeError(error);
        _artistsLoading = false;
      });
    }
  }

  /// Subsonic has no recently played artists call. The row lists the
  /// artists of the recently played albums, newest first, each once. The
  /// artist image comes from the artist list already loaded for the
  /// Artists row; the album cover stands in until then.
  void _deriveRecentArtists() {
    final known = {for (final artist in _artists) artist.id: artist};
    final seen = <String>{};
    _recentArtists.clear();
    for (final album in _recent) {
      final id = album.artistId;
      if (id == null || id.isEmpty || !seen.add(id)) continue;
      final listed = known[id];
      final image = listed?.coverArt;
      _recentArtists.add(
        Artist(
          id: id,
          name: listed?.name ?? album.artist,
          albumCount: listed?.albumCount ?? 0,
          coverArt: image != null && image.isNotEmpty ? image : album.artworkId,
        ),
      );
    }
  }

  List<Artist> get _visibleArtists {
    final letter = _artistLetter;
    if (letter == null) return const [];
    return [
      for (final artist in _artists)
        if (libraryLetter(artist.name) == letter) artist,
    ];
  }

  /// Suggestions follow the chosen track, but only once it is playing, so
  /// getSimilarSongs never delays the start of the audio. Rapid skipping
  /// only loads suggestions for the track that finally plays.
  void _followTrackChoice(int startedChoice) {
    if (startedChoice == _seenTrackChoice) return;
    _seenTrackChoice = startedChoice;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _seenTrackChoice != startedChoice) return;
      _loadSuggested(context.read<PlayerController>().trackChoiceSong);
    });
  }

  /// Fills the same rows from the lists saved on the phone.
  void _applyOffline(BuildContext context) {
    final downloads = context.watch<DownloadController>();
    final recent = context.watch<OfflineRecentController>();
    final favorites = context.watch<OfflineFavoriteController>();
    final playlists = context.watch<OfflinePlaylistController>();
    final library = downloads.libraryAlbums;
    final tracks = downloads.libraryTracks;
    final artists = downloads.libraryArtists;
    _recent
      ..clear()
      ..addAll(recent.albumsFor(library));
    _recentArtists
      ..clear()
      ..addAll(recent.artistsFor(library));
    _favorites
      ..clear()
      ..addAll(favorites.songsFor(tracks));
    _playlists
      ..clear()
      ..addAll(playlists.playlistsFor(tracks));
    _artists
      ..clear()
      ..addAll(artists);
    _recentLoading = false;
    _recentError = null;
    _favoritesLoading = false;
    _favoritesError = null;
    _playlistsLoading = false;
    _playlistsError = null;
    _artistsLoading = false;
    _artistsError = null;
    _albumsLoading = false;
    _albumsError = null;
    _suggestedLoading = false;
    _suggestedError = null;
    _suggested.clear();
    _albumLetter ??=
        firstLibraryLetter(library.map((album) => album.name)) ??
        libraryAlphabet.first;
    _artistLetter ??= firstLibraryLetter(artists.map((artist) => artist.name));
    final albumLetter = _albumLetter;
    _albums
      ..clear()
      ..addAll([
        for (final album in library)
          if (albumLetter != null && libraryLetter(album.name) == albumLetter)
            album,
      ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_phoneOffline) {
      _applyOffline(context);
    } else {
      // Only the started choice is watched. Watching the whole player rebuilt
      // this page (kept alive under every other page) on each player event.
      _followTrackChoice(
        context.select<PlayerController, int>(
          (player) => player.startedTrackChoice,
        ),
      );
      final favoriteUpdates = context.watch<FavoriteUpdates>().generation;
      if (favoriteUpdates != _seenFavorites) {
        _seenFavorites = favoriteUpdates;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadFavorites();
        });
      }
      final playlistUpdates = context.watch<PlaylistUpdates>().generation;
      if (playlistUpdates != _seenPlaylists) {
        _seenPlaylists = playlistUpdates;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadPlaylists();
        });
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = !kIsWeb;
        return _HomeMetrics(
          cover: WebHomeLayout.coverWidth(constraints.maxWidth, mobile: mobile),
          albumTitleSize: mobile ? 13 : 14,
          child: _page(context),
        );
      },
    );
  }

  Widget _page(BuildContext context) {
    final l10n = context.l10n;
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _SectionTitle(l10n.homeRecent)),
          SliverToBoxAdapter(child: _recentBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.homeRecentArtists)),
          SliverToBoxAdapter(child: _recentArtistsBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.homeSuggested)),
          SliverToBoxAdapter(child: _suggestedBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.homeFavoriteTracks)),
          SliverToBoxAdapter(child: _favoritesBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.homePlaylists)),
          SliverToBoxAdapter(child: _playlistsBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.albums)),
          SliverToBoxAdapter(
            child: _LetterBar(
              selected: _albumLetter,
              onSelected: (letter) {
                if (_phoneOffline) {
                  setState(() => _albumLetter = letter);
                } else {
                  _searchAlbums(letter);
                }
              },
            ),
          ),
          SliverToBoxAdapter(child: _albumsBody()),
          SliverToBoxAdapter(child: _SectionTitle(l10n.artists)),
          SliverToBoxAdapter(
            child: _LetterBar(
              selected: _artistLetter,
              onSelected: (letter) => setState(() => _artistLetter = letter),
            ),
          ),
          SliverToBoxAdapter(child: _artistsBody()),
          const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
        ],
      ),
    );
  }

  Widget _recentBody() {
    if (_recentLoading && _recent.isEmpty) return const _SectionProgress();
    if (_recentError != null && _recent.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _recentError!));
    }
    if (_recent.isEmpty) return _SectionMessage(context.l10n.noRecentAlbums);
    return _Rail(
      itemCount: _recent.length < _recentShown ? _recent.length : _recentShown,
      itemBuilder: (context, index) {
        final album = _recent[index];
        final metrics = _HomeMetrics.of(context);
        return SizedBox(
          width: metrics.cover,
          child: AlbumCard(
            album: album,
            titleSize: metrics.albumTitleSize,
            onTap: () => openAlbum(context, album),
          ),
        );
      },
    );
  }

  Widget _recentArtistsBody() {
    if (_recentLoading && _recent.isEmpty) return const _SectionProgress();
    if (_recentError != null && _recent.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _recentError!));
    }
    if (_recentArtists.isEmpty) {
      return _SectionMessage(context.l10n.noRecentArtists);
    }
    return _Rail(
      itemCount: _recentArtists.length,
      itemBuilder: (context, index) {
        final artist = _recentArtists[index];
        return _ArtistCard(
          artist: artist,
          onTap: () => openArtist(context, artist),
        );
      },
    );
  }

  Widget _favoritesBody() {
    if (_favoritesLoading && _favorites.isEmpty) {
      return const _SectionProgress();
    }
    if (_favoritesError != null && _favorites.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _favoritesError!));
    }
    if (_favorites.isEmpty) {
      return _SectionMessage(
        _phoneOffline
            ? context.l10n.noOfflineFavoritesDetail
            : context.l10n.noFavoriteTracks,
      );
    }
    return _Rail(
      itemCount: _favorites.length,
      itemBuilder: (context, index) {
        final song = _favorites[index];
        return _TrackCard(
          song: song,
          onTap: () {
            context.read<PlayerController>().playSongs(
              _favorites,
              startIndex: index,
              shuffle: false,
              queueTitle: context.l10n.tabFavorites,
            );
          },
        );
      },
    );
  }

  Widget _suggestedBody() {
    if (_phoneOffline) {
      return _SectionMessage(context.l10n.homeSuggestedOffline);
    }
    if (_seenTrackChoice == 0 &&
        _suggested.isEmpty &&
        _suggestedError == null) {
      return _SectionMessage(context.l10n.homeSuggestedIdle);
    }
    if (_suggestedLoading && _suggested.isEmpty) {
      return const _SectionProgress();
    }
    if (_suggestedError != null && _suggested.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _suggestedError!));
    }
    if (_suggested.isEmpty) return _SectionMessage(context.l10n.radioEmpty);
    return _Rail(
      itemCount: _suggested.length,
      itemBuilder: (context, index) {
        final song = _suggested[index];
        return _TrackCard(
          song: song,
          onTap: () {
            context.read<PlayerController>().playSongs(
              _suggested,
              startIndex: index,
              shuffle: false,
              queueTitle: context.l10n.homeSuggested,
            );
          },
        );
      },
    );
  }

  Widget _playlistsBody() {
    if (_playlistsLoading && _playlists.isEmpty) {
      return const _SectionProgress();
    }
    if (_playlistsError != null && _playlists.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _playlistsError!));
    }
    if (_playlists.isEmpty) {
      return _SectionMessage(
        _phoneOffline
            ? context.l10n.noOfflinePlaylistsDetail
            : context.l10n.noPlaylists,
      );
    }
    return _Rail(
      itemCount: _playlists.length,
      itemBuilder: (context, index) {
        final playlist = _playlists[index];
        return _PlaylistCard(
          playlist: playlist,
          onTap: () => openPlaylist(context, playlist),
        );
      },
    );
  }

  Widget _albumsBody() {
    if (_albumsLoading && _albums.isEmpty) return const _SectionProgress();
    if (_albumsError != null && _albums.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _albumsError!));
    }
    if (_albums.isEmpty) return _SectionMessage(context.l10n.noAlbums);
    return _Rail(
      itemCount: _albums.length,
      itemBuilder: (context, index) {
        final album = _albums[index];
        final metrics = _HomeMetrics.of(context);
        return SizedBox(
          width: metrics.cover,
          child: AlbumCard(
            album: album,
            titleSize: metrics.albumTitleSize,
            onTap: () => openAlbum(context, album),
          ),
        );
      },
    );
  }

  Widget _artistsBody() {
    final visible = _visibleArtists;
    if (_artistsLoading && _artists.isEmpty) return const _SectionProgress();
    if (_artistsError != null && _artists.isEmpty) {
      return _SectionMessage(localizeMessage(context.l10n, _artistsError!));
    }
    if (visible.isEmpty) return _SectionMessage(context.l10n.noArtists);
    return _Rail(
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final artist = visible[index];
        return _ArtistCard(
          artist: artist,
          onTap: () => openArtist(context, artist),
        );
      },
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final metrics = _HomeMetrics.of(context);
    return SizedBox(
      height: WebHomeLayout.railHeightFor(metrics.cover),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: itemCount,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: WebHomeLayout.titleHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _SectionProgress extends StatelessWidget {
  const _SectionProgress();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: WebHomeLayout.emptyHeight,
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      ),
    );
  }
}

class _SectionMessage extends StatelessWidget {
  const _SectionMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: WebHomeLayout.emptyHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted),
          ),
        ),
      ),
    );
  }
}

class _LetterBar extends StatelessWidget {
  const _LetterBar({required this.selected, required this.onSelected});

  final String? selected;
  final ValueChanged<String> onSelected;

  static const _cell = 32.0;
  static const _sidePadding = 8.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: WebHomeLayout.alphabetHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.maxWidth - _sidePadding * 2;
          // Wide enough: spread the letters over the whole width so Z ends
          // at the right edge. Each letter's touch area fills its share.
          if (room >= libraryAlphabet.length * _cell) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
              child: Row(
                children: [
                  for (final letter in libraryAlphabet)
                    Expanded(child: _letter(letter)),
                ],
              ),
            );
          }
          // Too narrow for every letter: scroll as before.
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
            itemCount: libraryAlphabet.length,
            itemBuilder: (context, index) =>
                SizedBox(width: _cell, child: _letter(libraryAlphabet[index])),
          );
        },
      ),
    );
  }

  Widget _letter(String letter) {
    final on = letter == selected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => onSelected(letter),
        child: Center(
          child: Container(
            width: _cell,
            height: 36,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: on ? AppColors.accent : Colors.transparent,
              shape: const StadiumBorder(),
            ),
            child: Text(
              letter,
              style: TextStyle(
                color: on ? AppColors.onAccent : AppColors.text,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard({required this.song, required this.onTap});

  final Song song;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final art = _localCover(context, song.artworkId, 300);
    return SizedBox(
      width: _HomeMetrics.of(context).cover,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoverImage(
                  url: art.$1,
                  filePath: art.$2,
                  icon: Icons.music_note_rounded,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                displayName(context.l10n, song.artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.artist, required this.onTap});

  final Artist artist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final art = _localCover(context, artist.coverArt, 300);
    return SizedBox(
      width: _HomeMetrics.of(context).cover,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoverImage(
                  url: art.$1,
                  filePath: art.$2,
                  icon: Icons.person_rounded,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatAlbumCount(context.l10n, artist.albumCount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist, required this.onTap});

  final Playlist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final art = _localCover(context, playlist.artworkId, 300);
    return SizedBox(
      width: _HomeMetrics.of(context).cover,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoverImage(
                  url: art.$1,
                  filePath: art.$2,
                  icon: Icons.queue_music_rounded,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatTrackCount(context.l10n, playlist.songCount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

(String?, String?) _localCover(
  BuildContext context,
  String? artworkId,
  int size,
) {
  final file = context.read<DownloadController>().coverFile(artworkId);
  final client = context.read<SessionController>().client;
  final url = file == null && serverArtwork(artworkId)
      ? client?.coverUri(artworkId, size: size)?.toString()
      : null;
  return (url, file);
}

class _HomeMetrics extends InheritedWidget {
  const _HomeMetrics({
    required this.cover,
    required this.albumTitleSize,
    required super.child,
  });

  final double cover;
  final double albumTitleSize;

  static _HomeMetrics of(BuildContext context) {
    final metrics = context.dependOnInheritedWidgetOfExactType<_HomeMetrics>();
    return metrics!;
  }

  @override
  bool updateShouldNotify(_HomeMetrics oldWidget) {
    return cover != oldWidget.cover ||
        albumTitleSize != oldWidget.albumTitleSize;
  }
}
