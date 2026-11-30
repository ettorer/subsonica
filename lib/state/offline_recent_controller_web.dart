import 'package:flutter/foundation.dart';

import '../models/library.dart';

/// The browser home reads recent albums from the server.
class OfflineRecentController extends ChangeNotifier {
  var ready = false;

  Future<void> init() async {
    ready = true;
  }

  List<Album> albumsFor(List<Album> library) => const [];

  List<Artist> artistsFor(List<Album> library) => const [];

  void note(Song song) {}
}
