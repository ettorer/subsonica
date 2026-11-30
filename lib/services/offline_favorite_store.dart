import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_favorites.dart';

class OfflineFavoriteStore {
  OfflineFavoriteStore(this.file);

  final File file;

  static Future<OfflineFavoriteStore> open() async {
    final root = await getApplicationSupportDirectory();
    final file = File(p.join(root.path, 'offline', 'favorites.json'));
    await file.parent.create(recursive: true);
    return OfflineFavoriteStore(file);
  }

  Future<OfflineFavoritesData> load() async {
    if (!file.existsSync()) return const OfflineFavoritesData();
    try {
      final raw = jsonDecode(await file.readAsString());
      return decodeFavorites(raw);
    } catch (_) {
      return const OfflineFavoritesData();
    }
  }

  Future<void> save(OfflineFavoritesData data) async {
    await file.parent.create(recursive: true);
    final text = const JsonEncoder.withIndent('  ')
        .convert(encodeFavorites(data));
    await file.writeAsString('$text\n');
  }
}
