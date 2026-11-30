import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/services/phone_catalog.dart';

void main() {
  test('counts an album after its cover and files are read', () {
    final count = AlbumImportCount(['album-a', 'album-b']);
    count.addFile('album-a');
    count.addFile('album-a');
    count.addFile('album-b');
    count.seal();

    expect(count.coverRead('album-a'), isFalse);
    expect(count.fileRead('album-a'), isFalse);
    expect(count.fileRead('album-a'), isTrue);
    expect(count.albums, 1);

    expect(count.fileRead('album-b'), isFalse);
    expect(count.coverRead('album-b'), isTrue);
    expect(count.albums, 2);
  });

  test('skips a hidden-only album and an empty id', () {
    final count = AlbumImportCount(['album-a']);
    count.addFile('album-a');
    count.addFile('hidden-album');
    count.addFile(null);
    count.seal();

    expect(count.fileRead('hidden-album'), isFalse);
    expect(count.coverRead('hidden-album'), isFalse);
    expect(count.fileRead(null), isFalse);
    expect(count.albums, 0);

    expect(count.coverRead('album-a'), isFalse);
    expect(count.fileRead('album-a'), isTrue);
    expect(count.albums, 1);
    expect(count.fileRead('album-a'), isFalse);
  });
}
