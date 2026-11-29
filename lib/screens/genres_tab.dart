import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/library.dart';
import '../services/subsonic_api.dart';
import '../state/session_controller.dart';
import '../l10n/context_l10n.dart';
import '../theme/app_colors.dart';
import '../util/format.dart';
import '../widgets/message_page.dart';
import 'collection_screen.dart';

class GenresTab extends StatefulWidget {
  const GenresTab({super.key, this.filter = ''});

  /// Text typed in the search box. Only genres whose name contains it are
  /// listed, ignoring case and accents. Nothing is asked from the server.
  final String filter;

  @override
  State<GenresTab> createState() => _GenresTabState();
}

class _GenresTabState extends State<GenresTab> {
  List<Genre> _genres = const [];
  var _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final client = context.read<SessionController>().client;
    if (client == null) return;
    setState(() {
      _loading = _genres.isEmpty;
      _error = null;
    });
    try {
      final genres = await client.getGenres();
      if (!mounted) return;
      setState(() {
        _genres = genres;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeError(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _genres.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _genres.isEmpty) {
      return MessagePage(
        icon: Icons.cloud_off_rounded,
        title: context.l10n.genresUnavailable,
        detail: localizeMessage(context.l10n, _error!),
        onRetry: _load,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _genres.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 120),
                MessagePage(
                  icon: Icons.sell_outlined,
                  title: context.l10n.noGenres,
                  detail: context.l10n.noGenreTags,
                ),
              ],
            )
          : _genreList(context),
    );
  }

  Widget _genreList(BuildContext context) {
    final wanted = foldForSearch(widget.filter.trim());
    final genres = wanted.isEmpty
        ? _genres
        : [
            for (final genre in _genres)
              if (foldForSearch(genre.name).contains(wanted)) genre,
          ];
    if (genres.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          MessagePage(icon: Icons.sell_outlined, title: context.l10n.noGenres),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: genres.length,
      itemBuilder: (context, index) {
        final genre = genres[index];
        return ListTile(
          leading: const CircleAvatar(
            backgroundColor: AppColors.surfaceHigh,
            foregroundColor: AppColors.accent,
            child: Icon(Icons.sell_rounded, size: 18),
          ),
          title: Text(genre.name),
          subtitle: Text(
            '${formatTrackCount(context.l10n, genre.songCount)} · ${formatAlbumCount(context.l10n, genre.albumCount)}',
          ),
          onTap: () => openGenre(context, genre),
        );
      },
    );
  }
}

const _accentFolds = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

/// Lower case without common accents, so "Électro" matches "electro".
String foldForSearch(String text) {
  final lower = text.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    out.write(_accentFolds[char] ?? char);
  }
  return out.toString();
}
