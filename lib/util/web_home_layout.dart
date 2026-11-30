/// Cover width for the home rows. 142 is a quarter under the 190px album grid.
/// On a phone the cover shrinks so three fit across the row.
abstract final class WebHomeLayout {
  static const cover = 142.0;
  static const labelBlock = 52.0;
  static const railHeight = cover + labelBlock;
  static const titleHeight = 48.0;
  static const emptyHeight = 56.0;
  static const alphabetHeight = 44.0;
  static const railPadding = 32.0;
  static const railGap = 12.0;

  static double coverWidth(double viewport, {required bool mobile}) {
    if (!mobile) return cover;
    final tile = (viewport - railPadding - railGap * 2) / 3;
    if (tile < 84) return 84;
    if (tile > cover) return cover;
    return tile;
  }

  static double railHeightFor(double coverWidth) => coverWidth + labelBlock;
}
