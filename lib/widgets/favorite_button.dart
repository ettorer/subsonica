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
import '../state/session_controller.dart';
import '../theme/app_colors.dart';

class FavoriteButton extends StatefulWidget {
  const FavoriteButton({super.key, required this.song});

  final Song song;

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  var _busy = false;

  Future<void> _toggle() async {
    final client = context.read<SessionController>().client;
    final updates = context.read<FavoriteUpdates>();
    final offline = _offlineFavorites(context);
    if (_busy) return;
    if (!offline && (client == null || widget.song.id.startsWith('phone:'))) {
      return;
    }
    final song = widget.song;
    final previous = updates.starredFor(song);
    final next = !previous;
    setState(() => _busy = true);
    updates.setStarred(song.id, next);
    try {
      if (offline) {
        await context.read<OfflineFavoriteController>().setTrack(song, next);
      } else {
        await client!.setStarred(song.id, starred: next);
      }
    } catch (error) {
      updates.setStarred(song.id, previous);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localizeMessage(context.l10n, describeError(error))),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final starred = context.watch<FavoriteUpdates>().starredFor(widget.song);
    return IconButton(
      tooltip: starred ? context.l10n.unfavorite : context.l10n.addToFavorites,
      onPressed: _busy ? null : _toggle,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      icon: Icon(
        starred ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: 22,
        color: starred ? AppColors.accent : AppColors.muted,
      ),
    );
  }
}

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
