import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../models/library.dart';
import '../services/offline_favorites.dart';
import '../services/subsonic_api.dart';
import '../state/downloads.dart';
import '../state/favorite_updates.dart';
import '../state/offline_favorites.dart';
import '../state/player_controller.dart';
import '../state/session_controller.dart';
import '../screens/artist_screen.dart';
import '../screens/lyrics_screen.dart';
import '../theme/app_colors.dart';

class AlbumControls extends StatefulWidget {
  const AlbumControls({
    super.key,
    required this.albumId,
    required this.songs,
    required this.queueTitle,
    this.large = false,
  });

  final String albumId;
  final List<Song> songs;
  final String queueTitle;

  /// Two rows of big buttons for the web album page used in the car.
  final bool large;

  @override
  State<AlbumControls> createState() => _AlbumControlsState();
}

class _AlbumControlsState extends State<AlbumControls> {
  var _starring = false;

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoriteUpdates>();
    final songs = widget.songs;
    final enabled = songs.isNotEmpty;
    final starred = enabled && songs.every(favorites.starredFor);
    final offline = _offlineFavorites(context);
    return PlaybackBar(
      songs: songs,
      queueTitle: widget.queueTitle,
      large: widget.large,
      starred: starred,
      favoriteTooltip: starred
          ? context.l10n.unfavoriteAlbum
          : context.l10n.favoriteAlbum,
      onFavorite:
          enabled &&
              !_starring &&
              (offline || !widget.albumId.startsWith('phone-album:'))
          ? () => _toggleFavorite(starred)
          : null,
    );
  }

  Future<void> _toggleFavorite(bool starred) async {
    final client = context.read<SessionController>().client;
    final updates = context.read<FavoriteUpdates>();
    final offline = _offlineFavorites(context);
    if (_starring || (!offline && client == null)) return;
    final next = !starred;
    if (offline) {
      setState(() => _starring = true);
      for (final song in widget.songs) {
        updates.setStarred(song.id, next);
      }
      try {
        await context.read<OfflineFavoriteController>().setAlbum(
          Album(
            id: widget.albumId,
            name: widget.queueTitle,
            artist: widget.songs.first.artist,
            coverArt: widget.songs.first.artworkId,
            songCount: widget.songs.length,
            songs: widget.songs,
          ),
          widget.songs,
          next,
        );
      } catch (error) {
        for (final song in widget.songs) {
          updates.setStarred(song.id, starred);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeMessage(context.l10n, describeError(error))),
          ),
        );
      } finally {
        if (mounted) setState(() => _starring = false);
      }
      return;
    }
    setState(() => _starring = true);
    for (final song in widget.songs) {
      updates.setStarred(song.id, next);
    }
    try {
      await client!.setAlbumStarred(widget.albumId, starred: next);
    } catch (error) {
      for (final song in widget.songs) {
        updates.setStarred(song.id, starred);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeMessage(context.l10n, describeError(error))),
        ),
      );
    } finally {
      if (mounted) setState(() => _starring = false);
    }
  }
}

class PlaylistControls extends StatefulWidget {
  const PlaylistControls({
    super.key,
    required this.songs,
    required this.queueTitle,
    this.large = false,
    this.favorite = true,
  });

  final List<Song> songs;
  final String queueTitle;
  final bool favorite;

  /// Two rows of big buttons for the web playlist page used in the car.
  final bool large;

  @override
  State<PlaylistControls> createState() => _PlaylistControlsState();
}

class _PlaylistControlsState extends State<PlaylistControls> {
  var _starring = false;

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoriteUpdates>();
    final client = context.read<SessionController>().client;
    final songs = widget.songs;
    final enabled = songs.isNotEmpty;
    final starred = enabled && songs.every(favorites.starredFor);
    final offline = _offlineFavorites(context);
    return PlaybackBar(
      songs: songs,
      queueTitle: widget.queueTitle,
      large: widget.large,
      starred: starred,
      favoriteTooltip: starred
          ? context.l10n.unfavoritePlaylist
          : context.l10n.favoritePlaylist,
      onFavorite:
          widget.favorite &&
              enabled &&
              !_starring &&
              (offline || client != null)
          ? () => _toggleFavorite(starred)
          : null,
    );
  }

  Future<void> _toggleFavorite(bool starred) async {
    final client = context.read<SessionController>().client;
    final updates = context.read<FavoriteUpdates>();
    final offline = _offlineFavorites(context);
    if (_starring || (!offline && client == null)) return;
    final next = !starred;
    if (offline) {
      final ids = [for (final song in widget.songs) song.id];
      setState(() => _starring = true);
      for (final id in ids) {
        updates.setStarred(id, next);
      }
      try {
        await context.read<OfflineFavoriteController>().setTracks(
          widget.songs,
          next,
        );
      } catch (error) {
        for (final id in ids) {
          updates.setStarred(id, starred);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeMessage(context.l10n, describeError(error))),
          ),
        );
      } finally {
        if (mounted) setState(() => _starring = false);
      }
      return;
    }
    final ids = [for (final song in widget.songs) song.id];
    setState(() => _starring = true);
    for (final id in ids) {
      updates.setStarred(id, next);
    }
    try {
      await client!.setSongsStarred(ids, starred: next);
    } catch (error) {
      for (final id in ids) {
        updates.setStarred(id, starred);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeMessage(context.l10n, describeError(error))),
        ),
      );
    } finally {
      if (mounted) setState(() => _starring = false);
    }
  }
}

/// Controls for a list that cannot be starred as a whole (a genre). The
/// heart stars the playing track instead, and is off when nothing plays.
class TrackFavoriteControls extends StatefulWidget {
  const TrackFavoriteControls({
    super.key,
    required this.songs,
    required this.queueTitle,
    this.large = false,
  });

  final List<Song> songs;
  final String queueTitle;
  final bool large;

  @override
  State<TrackFavoriteControls> createState() => _TrackFavoriteControlsState();
}

class _TrackFavoriteControlsState extends State<TrackFavoriteControls> {
  var _starring = false;

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoriteUpdates>();
    final song = context.select<PlayerController, Song?>(
      (player) => player.current,
    );
    final canStar = song != null && !song.id.startsWith('phone:');
    final starred = canStar && favorites.starredFor(song);
    final l10n = context.l10n;
    return PlaybackBar(
      songs: widget.songs,
      queueTitle: widget.queueTitle,
      large: widget.large,
      starred: starred,
      favoriteTooltip: starred ? l10n.unfavorite : l10n.addToFavorites,
      onFavorite: canStar && !_starring ? () => _toggle(song, starred) : null,
    );
  }

  Future<void> _toggle(Song song, bool starred) async {
    final client = context.read<SessionController>().client;
    final updates = context.read<FavoriteUpdates>();
    if (client == null || _starring) return;
    final next = !starred;
    setState(() => _starring = true);
    updates.setStarred(song.id, next);
    try {
      await client.setStarred(song.id, starred: next);
    } catch (error) {
      updates.setStarred(song.id, starred);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeMessage(context.l10n, describeError(error))),
        ),
      );
    } finally {
      if (mounted) setState(() => _starring = false);
    }
  }
}

class PlaybackBar extends StatelessWidget {
  const PlaybackBar({
    super.key,
    required this.songs,
    required this.queueTitle,
    required this.starred,
    required this.favoriteTooltip,
    required this.onFavorite,
    this.large = false,
    this.showFavorite = true,
  });

  final List<Song> songs;
  final String queueTitle;
  final bool starred;
  final String favoriteTooltip;
  final VoidCallback? onFavorite;
  final bool large;

  /// Genre lists have nothing to favorite as a whole.
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final enabled = songs.isNotEmpty;
    final current = enabled && player.matchesQueue(songs);
    final playing = current && player.playing;
    if (large) return _large(context, player, enabled, current, playing);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _IconControl(
            tooltip: current && player.shuffleEnabled
                ? context.l10n.shuffleOn
                : context.l10n.random,
            icon: Icons.shuffle_rounded,
            color: current && player.shuffleEnabled
                ? AppColors.accent
                : AppColors.muted,
            onPressed: enabled ? () => _random(player, current) : null,
          ),
          _IconControl(
            tooltip: context.l10n.previousTrack,
            icon: Icons.skip_previous_rounded,
            iconSize: 32,
            onPressed: enabled ? () => _previous(player, current) : null,
          ),
          const SizedBox(width: 6),
          _PlayControl(
            playing: playing,
            busy: current && player.buffering,
            onPressed: enabled ? () => _play(player, current) : null,
          ),
          const SizedBox(width: 6),
          _IconControl(
            tooltip: context.l10n.nextTrack,
            icon: Icons.skip_next_rounded,
            iconSize: 32,
            onPressed: enabled ? () => _next(player, current) : null,
          ),
          _IconControl(
            tooltip: favoriteTooltip,
            icon: starred
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: starred ? AppColors.accent : AppColors.muted,
            onPressed: onFavorite,
          ),
        ],
      ),
    );
  }

  /// Car layout: big previous, play and next on top; shuffle, artist and
  /// favorite below. Sizes are in [_CarSizes].
  Widget _large(
    BuildContext context,
    PlayerController player,
    bool enabled,
    bool current,
    bool playing,
  ) {
    final l10n = context.l10n;
    final shuffleOn = current && player.shuffleEnabled;
    final artistSong = current ? player.current : null;
    final artistOf = artistSong ?? (enabled ? songs.first : null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _BigIconControl(
                tooltip: l10n.previousTrack,
                icon: Icons.skip_previous_rounded,
                box: _CarSizes.skip,
                iconSize: _CarSizes.skipIcon,
                onPressed: enabled ? () => _previous(player, current) : null,
              ),
              _PlayControl(
                playing: playing,
                busy: current && player.buffering,
                size: _CarSizes.play,
                iconSize: _CarSizes.playIcon,
                onPressed: enabled ? () => _play(player, current) : null,
              ),
              _BigIconControl(
                tooltip: l10n.nextTrack,
                icon: Icons.skip_next_rounded,
                box: _CarSizes.skip,
                iconSize: _CarSizes.skipIcon,
                onPressed: enabled ? () => _next(player, current) : null,
              ),
            ],
          ),
          const SizedBox(height: _CarSizes.rowGap),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _BigIconControl(
                tooltip: shuffleOn ? l10n.shuffleOn : l10n.random,
                icon: Icons.shuffle_rounded,
                box: _CarSizes.small,
                iconSize: _CarSizes.smallIcon,
                color: shuffleOn ? AppColors.accent : AppColors.text,
                onPressed: enabled ? () => _random(player, current) : null,
              ),
              _BigIconControl(
                tooltip: l10n.showArtist,
                icon: Icons.person_rounded,
                box: _CarSizes.small,
                iconSize: _CarSizes.smallIcon,
                onPressed: artistOf == null
                    ? null
                    : () => _openSongArtist(context, artistOf),
              ),
              _BigIconControl(
                tooltip: l10n.lyrics,
                icon: Icons.lyrics_rounded,
                box: _CarSizes.small,
                iconSize: _CarSizes.smallIcon,
                onPressed: player.hasTrack ? () => openLyrics(context) : null,
              ),
              if (showFavorite)
                _BigIconControl(
                  tooltip: favoriteTooltip,
                  icon: starred
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  box: _CarSizes.small,
                  iconSize: _CarSizes.smallIcon,
                  color: starred ? AppColors.accent : AppColors.text,
                  onPressed: onFavorite,
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _random(PlayerController player, bool current) {
    if (current) {
      player.toggleShuffle();
      return;
    }
    player.playSongs(
      songs,
      startIndex: 0,
      shuffle: true,
      queueTitle: queueTitle,
    );
  }

  void _play(PlayerController player, bool current) {
    if (current) {
      player.togglePlayPause();
      return;
    }
    player.playSongs(
      songs,
      startIndex: 0,
      shuffle: false,
      queueTitle: queueTitle,
    );
  }

  void _previous(PlayerController player, bool current) {
    if (current) {
      player.previous();
      return;
    }
    final last = songs.length - 1;
    player.playSongs(
      songs,
      startIndex: last < 0 ? 0 : last,
      shuffle: false,
      queueTitle: queueTitle,
    );
  }

  void _next(PlayerController player, bool current) {
    if (current) {
      player.next();
      return;
    }
    player.playSongs(
      songs,
      startIndex: 0,
      shuffle: false,
      queueTitle: queueTitle,
    );
  }
}

/// Opens the artist page of [song], like "Show artist" in the player menu.
/// Without an artist id it searches the name and takes the exact match.
Future<void> _openSongArtist(BuildContext context, Song song) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final artistId = song.artistId?.trim();
  if (artistId != null && artistId.isNotEmpty) {
    navigator.push(artistPageRoute(Artist(id: artistId, name: song.artist)));
    return;
  }
  final name = song.artist.trim();
  final client = context.read<SessionController>().client;
  if (name.isEmpty || client == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          client == null ? l10n.connectToOpen : l10n.artistNotFound,
        ),
      ),
    );
    return;
  }
  try {
    final artists = (await client.search(name)).artists;
    if (artists.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.artistNotFound)));
      return;
    }
    final lowered = name.toLowerCase();
    final match = artists.firstWhere(
      (artist) => artist.name.toLowerCase() == lowered,
      orElse: () => artists.first,
    );
    navigator.push(artistPageRoute(match));
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(localizeMessage(l10n, describeError(error)))),
    );
  }
}

/// Touch sizes for the car layout, in logical pixels. The buttons have no
/// background of their own; the highlight shows on hover and press only.
abstract final class _CarSizes {
  static const play = 76.0;
  static const playIcon = 46.0;
  static const skip = 68.0;
  static const skipIcon = 48.0;
  static const small = 56.0;
  static const smallIcon = 32.0;

  /// Narrowest width that keeps at least [minTopGap] between the top
  /// buttons. Below it the whole block scales down.
  static const minTopGap = 36.0;
  static const minWidth = skip * 2 + play + minTopGap * 2 + 16;
  static const rowGap = 10.0;
}

class _BigIconControl extends StatelessWidget {
  const _BigIconControl({
    required this.tooltip,
    required this.icon,
    required this.box,
    required this.iconSize,
    required this.onPressed,
    this.color = AppColors.text,
  });

  final String tooltip;
  final IconData icon;
  final double box;
  final double iconSize;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: box,
      height: box,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: iconSize,
        color: color,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          minimumSize: Size(box, box),
          fixedSize: Size(box, box),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _IconControl extends StatelessWidget {
  const _IconControl({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 24,
    this.color = AppColors.text,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final double iconSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: iconSize,
      color: color,
      icon: Icon(icon),
    );
  }
}

class _PlayControl extends StatelessWidget {
  const _PlayControl({
    required this.playing,
    required this.busy,
    required this.onPressed,
    this.size = 52,
    this.iconSize = 30,
  });

  final bool playing;
  final bool busy;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: onPressed == null ? AppColors.surfaceHigh : AppColors.accent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: busy ? null : onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: busy
              ? Padding(
                  padding: EdgeInsets.all(size * 0.3),
                  child: const CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.onAccent,
                  ),
                )
              : Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: iconSize,
                  color: AppColors.onAccent,
                ),
        ),
      ),
    );
  }
}

/// Width under which the web album and playlist controls scale down.
const carControlsMinWidth = _CarSizes.minWidth;

bool _offlineFavorites(BuildContext context) {
  final session = context.read<SessionController>();
  final downloads = context.read<DownloadController>();
  return offlineFavoriteMode(
    web: kIsWeb,
    connected: session.isConnected,
    preferOffline: downloads.playFromDownloadsOnly,
    hasCompleted: downloads.hasCompleted,
  );
}
