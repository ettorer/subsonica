import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../models/library.dart';
import '../state/downloads.dart';
import '../state/offline_playlists.dart';
import '../state/playlist_updates.dart';
import '../theme/app_colors.dart';
import '../util/format.dart';
import '../widgets/choice_menu.dart';
import '../widgets/cover_image.dart';
import '../widgets/create_playlist_tile.dart';
import '../widgets/message_page.dart';
import '../widgets/playlist_name_dialog.dart';
import 'collection_screen.dart';

class OfflinePlaylistsPage extends StatelessWidget {
  const OfflinePlaylistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<DownloadController>().libraryTracks;
    final playlists = context.watch<OfflinePlaylistController>().playlistsFor(
      library,
    );
    return ListView.builder(
      itemCount: playlists.isEmpty ? 2 : playlists.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return CreatePlaylistTile(onTap: () => _create(context));
        }
        if (playlists.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 48),
            child: MessagePage(
              icon: Icons.queue_music_outlined,
              title: context.l10n.noPlaylists,
              detail: context.l10n.noOfflinePlaylistsDetail,
            ),
          );
        }
        final playlist = playlists[index - 1];
        final cover = context.read<DownloadController>().coverFile(
          playlist.artworkId,
        );
        return ListTile(
          leading: SizedBox(
            width: 48,
            height: 48,
            child: CoverImage(
              url: null,
              filePath: cover,
              icon: Icons.queue_music_rounded,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          title: Text(
            playlist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(formatTrackCount(context.l10n, playlist.songCount)),
          onTap: () => openPlaylist(context, playlist),
          onLongPress: () => _openMenu(context, playlist),
        );
      },
    );
  }

  Future<void> _create(BuildContext context) async {
    final name = await askPlaylistName(
      context,
      title: context.l10n.newPlaylist,
      confirmLabel: context.l10n.create,
    );
    if (!context.mounted || name == null || name.isEmpty) return;
    await context.read<OfflinePlaylistController>().create(name);
    if (!context.mounted) return;
    context.read<PlaylistUpdates>().notifyChanged();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.createdPlaylist(name))));
  }

  Future<void> _openMenu(BuildContext context, Playlist playlist) async {
    final action = await showChoiceMenu(context, [
      MenuChoice(
        value: 'rename',
        icon: Icons.drive_file_rename_outline_rounded,
        label: context.l10n.rename,
      ),
      MenuChoice(
        value: 'delete',
        icon: Icons.delete_outline_rounded,
        label: context.l10n.delete,
      ),
    ]);
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'rename':
        await _rename(context, playlist);
      case 'delete':
        await _delete(context, playlist);
    }
  }

  Future<void> _rename(BuildContext context, Playlist playlist) async {
    final name = await askPlaylistName(
      context,
      title: context.l10n.renamePlaylist,
      confirmLabel: context.l10n.rename,
      initialName: playlist.name,
    );
    if (!context.mounted ||
        name == null ||
        name.isEmpty ||
        name == playlist.name) {
      return;
    }
    await context.read<OfflinePlaylistController>().rename(playlist.id, name);
    if (!context.mounted) return;
    context.read<PlaylistUpdates>().notifyChanged();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.renamedPlaylist(name))));
  }

  Future<void> _delete(BuildContext context, Playlist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(context.l10n.deletePlaylist),
          content: Text(context.l10n.deletePlaylistBody(playlist.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.cancel),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.l10n.delete),
            ),
          ],
        );
      },
    );
    if (!context.mounted || confirmed != true) return;
    await context.read<OfflinePlaylistController>().delete(playlist.id);
    if (!context.mounted) return;
    context.read<PlaylistUpdates>().notifyChanged();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.deletedPlaylist(playlist.name))),
    );
  }
}
