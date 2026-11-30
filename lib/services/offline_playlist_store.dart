import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_playlist_codec.dart';

class OfflinePlaylistStore {
  OfflinePlaylistStore(this.file);

  final File file;

  static Future<OfflinePlaylistStore> open() async {
    final root = await getApplicationSupportDirectory();
    final file = File(p.join(root.path, 'offline', 'playlists.json'));
    await file.parent.create(recursive: true);
    return OfflinePlaylistStore(file);
  }

  Future<List<OfflinePlaylistData>> load() async {
    if (!file.existsSync()) return const [];
    try {
      final raw = jsonDecode(await file.readAsString());
      return decodePlaylists(raw);
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<OfflinePlaylistData> playlists) async {
    await file.parent.create(recursive: true);
    final text = const JsonEncoder.withIndent('  ')
        .convert(encodePlaylists(playlists));
    await file.writeAsString('$text\n');
  }
}
