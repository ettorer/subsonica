/// Names for a Music-folder file. A missing title tag uses the file name,
/// and a missing album tag uses the folder that holds the file.
class PhoneTrackNames {
  const PhoneTrackNames({
    required this.title,
    required this.album,
    required this.albumId,
  });

  final String title;
  final String album;
  final String albumId;
}

const _audioExtensions = {
  '.mp3',
  '.flac',
  '.m4a',
  '.ogg',
  '.wav',
  '.aac',
  '.opus',
};

PhoneTrackNames phoneTrackNames({
  String? title,
  String? album,
  int? albumMediaId,
  String path = '',
  String displayName = '',
}) {
  final fileName = displayName.trim().isNotEmpty
      ? displayName.trim()
      : _fileName(path);
  final stem = _stem(fileName);
  final titleTag = _tag(title);
  final albumTag = _tag(album);
  final folder = _folderName(path);
  return PhoneTrackNames(
    title: _title(titleTag, fileName, stem),
    album: albumTag ?? folder ?? 'Unknown album',
    albumId: albumTag != null && albumMediaId != null && albumMediaId > 0
        ? 'phone-album:$albumMediaId'
        : 'phone-album:folder:${_parent(path).toLowerCase()}',
  );
}

String _title(String? tag, String fileName, String? stem) {
  if (tag == null) return stem ?? 'Unknown track';
  final lower = tag.toLowerCase();
  if (lower == fileName.toLowerCase()) return stem ?? tag;
  if (stem != null && lower == stem.toLowerCase()) return stem;
  return tag;
}

String? _tag(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  if (lower == '<unknown>' ||
      lower == 'unknown' ||
      lower == 'unknown album' ||
      lower == 'unknown title') {
    return null;
  }
  return text;
}

String? _stem(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return null;
  final dot = trimmed.lastIndexOf('.');
  if (dot <= 0) return trimmed;
  final extension = trimmed.substring(dot).toLowerCase();
  if (!_audioExtensions.contains(extension)) return trimmed;
  final stem = trimmed.substring(0, dot).trim();
  if (stem.isEmpty) return null;
  return stem;
}

String _fileName(String path) {
  final slash = path.lastIndexOf(RegExp(r'[\\/]'));
  if (slash < 0) return path;
  return path.substring(slash + 1);
}

String? _folderName(String path) {
  final parent = _parent(path);
  if (parent.isEmpty) return null;
  final slash = parent.lastIndexOf(RegExp(r'[\\/]'));
  final name = (slash < 0 ? parent : parent.substring(slash + 1)).trim();
  if (name.isEmpty) return null;
  return name;
}

String _parent(String path) {
  final slash = path.lastIndexOf(RegExp(r'[\\/]'));
  if (slash <= 0) return path;
  return path.substring(0, slash);
}
