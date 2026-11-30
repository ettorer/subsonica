import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../models/library.dart';
import '../state/downloads.dart';
import '../state/offline_favorites.dart';
import '../state/session_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/collection_actions.dart';
import '../widgets/cover_image.dart';
import '../widgets/message_page.dart';
import '../widgets/song_tile.dart';
import 'collection_screen.dart';

class OfflineFavoritesPage extends StatelessWidget {
  const OfflineFavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<OfflineFavoriteController>();
    final downloads = context.watch<DownloadController>();
    final albums = favorites.albumsFor(downloads.libraryAlbums);
    final songs = favorites.songsFor(downloads.libraryTracks);
    if (albums.isEmpty && songs.isEmpty) {
      return MessagePage(
        icon: Icons.favorite_border_rounded,
        title: context.l10n.noFavorites,
        detail: context.l10n.noOfflineFavoritesDetail,
      );
    }
    return CustomScrollView(
      slivers: [
        if (songs.isNotEmpty)
          SliverToBoxAdapter(
            child: CollectionActions(
              songs: songs,
              queueTitle: context.l10n.tabFavorites,
            ),
          ),
        if (albums.isNotEmpty) ...[
          SliverToBoxAdapter(child: _SectionTitle(context.l10n.albums)),
          SliverList.builder(
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              return _AlbumRow(album: album);
            },
          ),
        ],
        if (songs.isNotEmpty) ...[
          SliverToBoxAdapter(child: _SectionTitle(context.l10n.tracks)),
          SongSliver(
            songs: songs,
            queueTitle: context.l10n.tabFavorites,
            showArtist: true,
            showCover: true,
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 12)),
      ],
    );
  }
}

class _AlbumRow extends StatelessWidget {
  const _AlbumRow({required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) {
    final downloads = context.read<DownloadController>();
    final client = context.read<SessionController>().client;
    final file = downloads.coverFile(album.artworkId);
    final cover = file == null && serverArtwork(album.artworkId)
        ? client?.coverUri(album.artworkId, size: 160)?.toString()
        : null;
    return ListTile(
      leading: SizedBox(
        width: 48,
        height: 48,
        child: CoverImage(
          url: cover,
          filePath: file,
          icon: Icons.album_rounded,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      title: Text(album.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(displayName(context.l10n, album.subtitle)),
      onTap: () => openAlbum(context, album),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
