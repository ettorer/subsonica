import 'package:flutter/foundation.dart';

import '../models/library.dart';
import 'offline_favorites.dart';

class FavoriteUpdates extends ChangeNotifier {
  var generation = 0;
  var useOfflineList = false;
  final Map<String, bool> _starred = {};
  OfflineFavoriteController? _offline;

  void bindOffline(OfflineFavoriteController controller) {
    _offline?.removeListener(notifyListeners);
    _offline = controller;
    controller.addListener(notifyListeners);
  }

  void setOfflineList(bool enabled) {
    if (enabled == useOfflineList) return;
    useOfflineList = enabled;
    _starred.clear();
    generation++;
    notifyListeners();
  }

  bool starredFor(Song song) {
    if (useOfflineList) {
      if (_starred.containsKey(song.id)) return _starred[song.id]!;
      return _offline?.containsTrack(song) ?? false;
    }
    return _starred[song.id] ?? song.starred;
  }

  void setStarred(String id, bool starred) {
    _starred[id] = starred;
    generation++;
    notifyListeners();
  }

  @override
  void dispose() {
    _offline?.removeListener(notifyListeners);
    super.dispose();
  }
}
