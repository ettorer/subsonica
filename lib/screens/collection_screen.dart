import 'dart:math';

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../models/library.dart';
import '../services/subsonic_api.dart';
import 'album_options_sheet.dart';
import '../state/downloads.dart';
import '../state/offline_playlists.dart';
import '../state/player_controller.dart';
import '../state/playlist_updates.dart';
import '../state/session_controller.dart';
import '../theme/app_colors.dart';
import '../util/format.dart';
import '../util/music_only.dart';
import '../widgets/album_controls.dart';
import '../widgets/collection_actions.dart';
import '../widgets/cover_image.dart';
import '../widgets/message_page.dart';
import '../widgets/mini_player.dart';
import '../widgets/shell_playback_bar.dart';
import '../widgets/song_tile.dart';

enum CollectionKind { album, playlist, genre }

void openAlbum(BuildContext context, Album album) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CollectionScreen(
        kind: CollectionKind.album,
        id: album.id,
        title: album.name,
        subtitle: album.subtitle,
        albumArtist: album.artist,
        coverArtId: album.artworkId,
        expectedCount: album.songCount,
      ),
    ),
  );
}

void openSongAlbum(BuildContext context, Song song) {
  final albumId = song.albumId;
  if (albumId == null || albumId.isEmpty) return;
  openAlbum(
    context,
    Album(
      id: albumId,
      name: song.album.isEmpty ? 'Album' : song.album,
      artist: song.artist,
      coverArt: song.coverArt,
    ),
  );
}

void openPlaylist(BuildContext context, Playlist playlist) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CollectionScreen(
        kind: CollectionKind.playlist,
        id: playlist.id,
        title: playlist.name,
        coverArtId: playlist.artworkId,
        expectedCount: playlist.songCount,
      ),
    ),
  );
}

void openGenre(BuildContext context, Genre genre) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CollectionScreen(
        kind: CollectionKind.genre,
        id: genre.name,
        title: genre.name,
        expectedCount: genre.songCount,
      ),
    ),
  );
}

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({
    super.key,
    required this.kind,
    required this.id,
    required this.title,
    this.subtitle,
    this.albumArtist,
    this.coverArtId,
    this.expectedCount,
  });

  final CollectionKind kind;
  final String id;
  final String title;
  final String? subtitle;
  final String? albumArtist;
  final String? coverArtId;
  final int? expectedCount;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late String _title;
  late String? _subtitle;
  late String? _albumArtist;
  late String? _coverArtId;
  late int _count;
  List<Song> _songs = const [];
  var _albumRating = 0;
  var _loading = true;
  String? _error;
  var _seenPlaylistUpdates = 0;
  var _removing = false;

  // Web album and playlist pages keep the playing row in view.
  final _trackScroll = ScrollController();
  final _activeKey = GlobalKey();
  PlayerController? _player;
  int? _seenIndex;
  String? _seenSongId;
  var _lastUserScroll = DateTime.fromMillisecondsSinceEpoch(0);
  var _revealTicket = 0;

  // Cover of the playing track while it belongs to this page. Null shows
  // the album or playlist cover.
  String? _playingArtId;
  var _artTicket = 0;

  bool get _webCollection => kIsWeb;

  /// A genre opens with a short first page so the list shows at once; the
  /// rest is added in the background, up to [_genreCap] tracks.
  static const _genreFirstPage = 100;
  static const _genrePage = 500;
  static const _genreCap = 3000;
  var _genreTicket = 0;

  @override
  void initState() {
    super.initState();
    if (_webCollection) {
      _player = context.read<PlayerController>()..addListener(_onPlayer);
      _seenIndex = _player!.index;
      _seenSongId = _player!.current?.id;
    }
    _title = widget.title;
    _subtitle = widget.subtitle;
    _albumArtist = widget.albumArtist;
    _coverArtId = widget.coverArtId;
    _count = widget.expectedCount ?? 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (widget.kind == CollectionKind.playlist &&
        widget.id.startsWith('offline-playlist:')) {
      _showOfflinePlaylist();
      return;
    }
    final client = context.read<SessionController>().client;
    final localAlbum =
        widget.kind == CollectionKind.album &&
        (client == null || widget.id.startsWith('phone-album:'));
    if (localAlbum) {
      if (!mounted) return;
      final songs = withoutMusicOnly(
        context.read<DownloadController>().songsForAlbum(widget.id),
      );
      setState(() {
        _songs = songs;
        _count = songs.length;
        _loading = false;
        _error = null;
      });
      return;
    }
    if (client == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = context.l10n.connectToOpen;
      });
      return;
    }
    setState(() {
      _loading = _songs.isEmpty;
      _error = null;
    });
    try {
      switch (widget.kind) {
        case CollectionKind.album:
          final album = await client.getAlbum(widget.id);
          if (!mounted) return;
          final songs = withoutMusicOnly(album.songs);
          setState(() {
            _title = album.name;
            _subtitle = album.subtitle;
            _albumArtist = album.artist;
            _coverArtId = album.artworkId;
            _count = songs.length;
            _songs = songs;
            _albumRating = album.userRating;
            _loading = false;
          });
          _revealCurrent(animate: false);
          _syncPlayingArt();
        case CollectionKind.playlist:
          final playlist = await client.getPlaylist(widget.id);
          if (!mounted) return;
          setState(() {
            _title = playlist.name;
            _coverArtId = playlist.artworkId;
            _count = playlist.songs.length;
            _songs = playlist.songs;
            _loading = false;
          });
          _revealCurrent(animate: false);
          _syncPlayingArt();
        case CollectionKind.genre:
          final ticket = ++_genreTicket;
          final songs = await client.getSongsByGenre(
            widget.id,
            count: _genreFirstPage,
          );
          if (!mounted || ticket != _genreTicket) return;
          setState(() {
            _count = songs.length;
            _songs = songs;
            _coverArtId = songs.isEmpty ? null : songs.first.artworkId;
            _loading = false;
          });
          _revealCurrent(animate: false);
          _syncPlayingArt();
          if (songs.length >= _genreFirstPage) {
            unawaited(_loadMoreGenre(client, ticket));
          }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = localizeMessage(context.l10n, describeError(error));
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayer);
    _trackScroll.dispose();
    super.dispose();
  }

  void _onPlayer() {
    final player = _player;
    if (player == null || !mounted) return;
    final index = player.index;
    final songId = player.current?.id;
    if (index == _seenIndex && songId == _seenSongId) return;
    _seenIndex = index;
    _seenSongId = songId;
    _syncPlayingArt();
    // Leave the list alone for a few seconds after the user scrolled it.
    final sinceUser = DateTime.now().difference(_lastUserScroll);
    if (sinceUser < const Duration(seconds: 4)) return;
    _revealCurrent();
  }

  void _noteUserScroll() => _lastUserScroll = DateTime.now();

  /// Shows the playing track's cover when the track is on this page. The
  /// new image is loaded first, so the old one stays until it can fade over.
  void _syncPlayingArt() {
    final player = _player;
    if (player == null || !mounted) return;
    final song = player.current;
    String? wanted;
    if (song != null &&
        serverArtwork(song.artworkId) &&
        song.artworkId != _coverArtId &&
        _songs.any((item) => item.id == song.id)) {
      wanted = song.artworkId;
    }
    if (wanted == _playingArtId) return;
    final ticket = ++_artTicket;
    final url = wanted == null
        ? null
        : context
              .read<SessionController>()
              .client
              ?.coverUri(wanted, size: 800)
              ?.toString();
    if (wanted == null || url == null) {
      setState(() => _playingArtId = null);
      return;
    }
    var failed = false;
    precacheImage(
      CachedNetworkImageProvider(url),
      context,
      onError: (_, _) => failed = true,
    ).then((_) {
      if (!mounted || ticket != _artTicket) return;
      // A track cover that fails to load leaves the page cover in place.
      setState(() => _playingArtId = failed ? null : wanted);
    });
  }

  /// Scrolls the track list so the playing track shows, only when it is
  /// off screen. Rows far away are not built yet, so the list first jumps
  /// near the estimated spot and then lines the row up exactly.
  void _revealCurrent({bool animate = true}) {
    final player = _player;
    if (player == null || _songs.isEmpty || !player.matchesQueue(_songs)) {
      return;
    }
    final index = player.index;
    if (index == null || index < 0 || index >= _songs.length) return;
    final ticket = ++_revealTicket;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ticket != _revealTicket || !_trackScroll.hasClients) {
        return;
      }
      if (_alignActive(animate)) return;
      final position = _trackScroll.position;
      final total = position.maxScrollExtent + position.viewportDimension;
      final estimate = total / _songs.length * index;
      final target = (estimate - position.viewportDimension * 0.3).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      _trackScroll.jumpTo(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ticket != _revealTicket) return;
        _alignActive(false);
      });
    });
  }

  /// Returns false when the playing row is not built.
  bool _alignActive(bool animate) {
    final rowContext = _activeKey.currentContext;
    if (rowContext == null || !_trackScroll.hasClients) return false;
    final box = rowContext.findRenderObject();
    if (box == null) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return false;
    final position = _trackScroll.position;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    if (position.pixels <= top && position.pixels >= bottom) return true;
    final target = viewport
        .getOffsetToReveal(box, 0.3)
        .offset
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (animate) {
      _trackScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _trackScroll.jumpTo(target);
    }
    return true;
  }

  /// Adds the remaining genre tracks page by page. When this list is
  /// already playing, the new tracks go to the end of the queue as well, so
  /// the page and the player stay the same list. Pages wait while a track
  /// is loading so they never slow the start of the audio.
  Future<void> _loadMoreGenre(SubsonicClient client, int ticket) async {
    final player = context.read<PlayerController>();
    while (mounted && ticket == _genreTicket && _songs.length < _genreCap) {
      for (var i = 0; i < 20 && player.buffering; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (!mounted || ticket != _genreTicket) return;
      final List<Song> page;
      try {
        page = await client.getSongsByGenre(
          widget.id,
          count: _genrePage,
          offset: _songs.length,
        );
      } catch (_) {
        return;
      }
      if (!mounted || ticket != _genreTicket || page.isEmpty) return;
      final room = _genreCap - _songs.length;
      final more = page.length > room ? page.sublist(0, room) : page;
      final playingHere = player.matchesQueue(_songs);
      setState(() {
        _songs = [..._songs, ...more];
        _count = _songs.length;
      });
      if (playingHere) unawaited(player.appendSongs(more));
      if (page.length < _genrePage) return;
    }
  }

  void _showOfflinePlaylist() {
    final playlists = context.read<OfflinePlaylistController>();
    if (!playlists.ready) {
      if (!mounted) return;
      setState(() {
        _loading = true;
        _error = null;
      });
      return;
    }
    final playlist = playlists.playlistFor(
      widget.id,
      context.read<DownloadController>().libraryTracks,
    );
    if (!mounted) return;
    if (playlist == null) {
      setState(() {
        _loading = false;
        _error = context.l10n.playlistNotFound;
      });
      return;
    }
    setState(() {
      _title = playlist.name;
      _songs = playlist.songs;
      _count = playlist.songs.length;
      _coverArtId = playlist.coverArt;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _removeTrack(int index) async {
    if (_removing || index < 0 || index >= _songs.length) return;
    if (widget.id.startsWith('offline-playlist:')) {
      final song = _songs[index];
      _removing = true;
      setState(() {
        _songs = [..._songs]..removeAt(index);
        _count = _songs.length;
      });
      await context.read<OfflinePlaylistController>().removeAt(
        widget.id,
        index,
      );
      if (!mounted) return;
      context.read<PlaylistUpdates>().notifyChanged();
      _removing = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.removedSong(song.title))),
      );
      return;
    }
    final client = context.read<SessionController>().client;
    if (client == null) return;
    final song = _songs[index];
    final previous = List<Song>.from(_songs);
    _removing = true;
    setState(() {
      _songs = [..._songs]..removeAt(index);
      _count = _songs.length;
    });
    try {
      await client.removeFromPlaylist(widget.id, index);
      if (!mounted) return;
      context.read<PlaylistUpdates>().notifyChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.removedSong(song.title))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _songs = previous;
        _count = previous.length;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeMessage(context.l10n, describeError(error))),
        ),
      );
    } finally {
      _removing = false;
    }
  }

  void _syncOfflinePlaylist(
    OfflinePlaylistController playlists,
    DownloadController downloads,
  ) {
    if (!playlists.ready) return;
    final playlist = playlists.playlistFor(widget.id, downloads.libraryTracks);
    if (playlist == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    if (_sameSongs(_songs, playlist.songs) && _title == playlist.name) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = playlists.playlistFor(
        widget.id,
        context.read<DownloadController>().libraryTracks,
      );
      if (current == null) {
        Navigator.of(context).maybePop();
        return;
      }
      if (_sameSongs(_songs, current.songs) && _title == current.name) return;
      setState(() {
        _title = current.name;
        _songs = current.songs;
        _count = current.songs.length;
        _coverArtId = current.coverArt;
        _loading = false;
        _error = null;
      });
    });
  }

  void _syncPhoneAlbum(DownloadController downloads) {
    if (!widget.id.startsWith('phone-album:')) return;
    final latest = withoutMusicOnly(downloads.songsForAlbum(widget.id));
    if (_sameSongs(_songs, latest)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = withoutMusicOnly(
        context.read<DownloadController>().songsForAlbum(widget.id),
      );
      if (_sameSongs(_songs, current)) return;
      if (current.isEmpty) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _songs = current;
        _count = current.length;
        _loading = false;
        _error = null;
      });
    });
  }

  bool _sameSongs(List<Song> left, List<Song> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i].id != right[i].id) return false;
    }
    return true;
  }

  IconData get _icon {
    return switch (widget.kind) {
      CollectionKind.album => Icons.album_rounded,
      CollectionKind.playlist => Icons.queue_music_rounded,
      CollectionKind.genre => Icons.sell_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == CollectionKind.playlist) {
      final updates = context.watch<PlaylistUpdates>().generation;
      if (updates != _seenPlaylistUpdates) {
        _seenPlaylistUpdates = updates;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load();
        });
      }
    }
    final client = context.read<SessionController>().client;
    final downloads = context.watch<DownloadController>();
    final offlinePlaylists = widget.id.startsWith('offline-playlist:')
        ? context.watch<OfflinePlaylistController>()
        : null;
    _syncPhoneAlbum(downloads);
    if (offlinePlaylists != null) {
      _syncOfflinePlaylist(offlinePlaylists, downloads);
    }
    final webCollection = _webCollection;
    final localCover = downloads.coverFile(_coverArtId);
    final cover = localCover != null || !serverArtwork(_coverArtId)
        ? null
        : client?.coverUri(_coverArtId, size: 800)?.toString();
    final playingArt = webCollection ? _playingArtId : null;
    final webCover = playingArt == null
        ? cover
        : client?.coverUri(playingArt, size: 800)?.toString();
    final width = MediaQuery.sizeOf(context).width;
    final side = (width - 96).clamp(180.0, 280.0);
    final appBar = AppBar(
      actions: [
        if (widget.kind == CollectionKind.album &&
            _songs.isNotEmpty &&
            !widget.id.startsWith('phone-album:'))
          IconButton(
            tooltip: context.l10n.options,
            onPressed: () => openAlbumOptions(
              context,
              albumId: widget.id,
              songs: _songs,
              serverRating: _albumRating,
            ),
            icon: const Icon(Icons.more_vert),
          ),
      ],
    );
    return Scaffold(
      appBar: webCollection ? null : appBar,
      body: webCollection
          ? _WebCollectionBody(
              appBar: appBar,
              cover: webCover,
              localCover: playingArt == null ? localCover : null,
              icon: _icon,
              title: _title,
              subtitle: _subtitle,
              countLabel: formatTrackCount(context.l10n, _count),
              controls: _transport(),
              onRefresh: _load,
              tracks: _trackSlivers(),
              scrollController: _trackScroll,
              onUserScroll: _noteUserScroll,
              currentAlbumId: widget.kind == CollectionKind.album
                  ? widget.id
                  : null,
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                            child: Column(
                              children: [
                                Center(
                                  child: SizedBox(
                                    width: side,
                                    height: side,
                                    child: CoverImage(
                                      url: cover,
                                      filePath: localCover,
                                      icon: _icon,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _title,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (_subtitle != null &&
                                    widget.kind == CollectionKind.album) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _subtitle!,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  formatTrackCount(context.l10n, _count),
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(child: _transport()),
                        ..._trackSlivers(),
                      ],
                    ),
                  ),
                ),
                ShellPlaybackBar(
                  onTrackTap: (song) => openSongAlbum(context, song),
                ),
              ],
            ),
    );
  }

  Widget _transport() {
    final songs = _loading ? const <Song>[] : _songs;
    return switch (widget.kind) {
      CollectionKind.album => AlbumControls(
        albumId: widget.id,
        songs: songs,
        queueTitle: _title,
        large: _webCollection,
      ),
      CollectionKind.playlist => PlaylistControls(
        songs: songs,
        queueTitle: _title,
        large: _webCollection,
        favorite: true,
      ),
      CollectionKind.genre when _webCollection => TrackFavoriteControls(
        songs: songs,
        queueTitle: _title,
        large: true,
      ),
      CollectionKind.genre => CollectionActions(
        songs: songs,
        queueTitle: _title,
      ),
    };
  }

  List<Widget> _trackSlivers() {
    if (_loading) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (_error != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: MessagePage(
            icon: Icons.cloud_off_rounded,
            title: context.l10n.couldNotLoadTracks,
            detail: _error,
            onRetry: _load,
          ),
        ),
      ];
    }
    if (_songs.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: MessagePage(
            icon: Icons.music_off_rounded,
            title: context.l10n.noTracks,
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.only(bottom: 12),
        sliver: SongSliver(
          songs: _songs,
          queueTitle: _title,
          showArtist: widget.kind != CollectionKind.album,
          albumArtist: _albumArtist,
          groupDiscs: widget.kind == CollectionKind.album,
          onRemove: widget.kind == CollectionKind.playlist
              ? _removeTrack
              : null,
          activeKey: _webCollection ? _activeKey : null,
        ),
      ),
    ];
  }
}

class _WebCollectionBody extends StatelessWidget {
  const _WebCollectionBody({
    required this.appBar,
    required this.cover,
    required this.localCover,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.countLabel,
    required this.controls,
    required this.onRefresh,
    required this.tracks,
    required this.currentAlbumId,
    required this.scrollController,
    required this.onUserScroll,
  });

  final PreferredSizeWidget appBar;
  final String? cover;
  final String? localCover;
  final IconData icon;
  final String title;
  final String? subtitle;
  final String countLabel;
  final Widget controls;
  final Future<void> Function() onRefresh;
  final List<Widget> tracks;
  final String? currentAlbumId;
  final ScrollController scrollController;
  final VoidCallback onUserScroll;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    SizedBox(
                      height: appBar.preferredSize.height,
                      child: appBar,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 16, 8),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            // Title, counts and the two rows of car-size
                            // controls. The cover gets what is left.
                            const reserved = 270.0;
                            final room = constraints.maxHeight - reserved;
                            final side = min(
                              constraints.maxWidth,
                              max(96.0, room),
                            );
                            // Scrolls only in a very short window, so
                            // nothing overflows.
                            return SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: SizedBox(
                                      width: side,
                                      height: side,
                                      child: AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 350,
                                        ),
                                        layoutBuilder: (current, previous) =>
                                            Stack(
                                              fit: StackFit.expand,
                                              children: [...previous, ?current],
                                            ),
                                        child: CoverImage(
                                          key: ValueKey(
                                            localCover ?? cover ?? '',
                                          ),
                                          url: cover,
                                          filePath: localCover,
                                          icon: icon,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    title,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (subtitle != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      subtitle!,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    countLabel,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: SizedBox(
                                      width: max(
                                        constraints.maxWidth,
                                        carControlsMinWidth,
                                      ),
                                      child: controls,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const VerticalDivider(
                width: 1,
                thickness: 1,
                color: AppColors.outline,
              ),
              Expanded(
                flex: 2,
                child: NotificationListener<UserScrollNotification>(
                  onNotification: (notification) {
                    if (notification.direction != ScrollDirection.idle) {
                      onUserScroll();
                    }
                    return false;
                  },
                  child: RefreshIndicator(
                    onRefresh: onRefresh,
                    child: CustomScrollView(
                      controller: scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: tracks,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        MiniPlayerSlot(
          transport: true,
          currentAlbumId: currentAlbumId,
          onTrackTap: (song) => openSongAlbum(context, song),
        ),
      ],
    );
  }
}
