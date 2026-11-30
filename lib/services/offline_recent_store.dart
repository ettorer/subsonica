import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_recent.dart';

class OfflineRecentStore {
  OfflineRecentStore(this.file);

  final File file;

  static Future<OfflineRecentStore> open() async {
    final root = await getApplicationSupportDirectory();
    final file = File(p.join(root.path, 'offline', 'recent.json'));
    await file.parent.create(recursive: true);
    return OfflineRecentStore(file);
  }

  Future<List<OfflineRecentAlbum>> load() async {
    if (!file.existsSync()) return const [];
    try {
      final raw = jsonDecode(await file.readAsString());
      return decodeRecent(raw);
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<OfflineRecentAlbum> albums) async {
    await file.parent.create(recursive: true);
    final text = const JsonEncoder.withIndent('  ')
        .convert(encodeRecent(albums));
    await file.writeAsString('$text\n');
  }
}
