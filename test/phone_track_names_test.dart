import 'package:flutter_test/flutter_test.dart';
import 'package:subsonica/services/phone_track_names.dart';

void main() {
  const path = '/storage/emulated/0/Music/Brasil/Amoroso/01-S Wonderful.mp3';

  test('uses the file name and folder when the tags are missing', () {
    final names = phoneTrackNames(
      title: '<unknown>',
      album: 'unknown',
      albumMediaId: 40,
      path: path,
      displayName: '01-S Wonderful.mp3',
    );
    expect(names.title, '01-S Wonderful');
    expect(names.album, 'Amoroso');
    expect(
      names.albumId,
      'phone-album:folder:/storage/emulated/0/music/brasil/amoroso',
    );
  });

  test('keeps a real title and album tag', () {
    final names = phoneTrackNames(
      title: 'Wave',
      album: 'Amoroso/Brasil',
      albumMediaId: 9,
      path: path,
      displayName: '05-Wave.mp3',
    );
    expect(names.title, 'Wave');
    expect(names.album, 'Amoroso/Brasil');
    expect(names.albumId, 'phone-album:9');
  });

  test('strips the extension when the catalog title is the file name', () {
    final names = phoneTrackNames(
      title: '05-Wave.mp3',
      album: '',
      path: path,
      displayName: '05-Wave.mp3',
    );
    expect(names.title, '05-Wave');
    expect(names.album, 'Amoroso');
  });

  test('groups untagged files in different folders apart', () {
    final first = phoneTrackNames(
      album: '<unknown>',
      albumMediaId: 3,
      path: '/storage/emulated/0/Music/One/a.mp3',
    );
    final second = phoneTrackNames(
      album: '<unknown>',
      albumMediaId: 3,
      path: '/storage/emulated/0/Music/Two/b.mp3',
    );
    expect(first.album, 'One');
    expect(second.album, 'Two');
    expect(first.albumId, isNot(second.albumId));
  });
}
