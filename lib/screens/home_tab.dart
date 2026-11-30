import 'package:flutter/material.dart';

import 'web_home.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, this.active = false, this.shownTick = 0});

  final bool active;
  final int shownTick;

  @override
  Widget build(BuildContext context) {
    return WebHome(active: active, shownTick: shownTick);
  }
}
