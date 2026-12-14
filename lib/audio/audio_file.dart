import 'package:path/path.dart' as p;

const _audioExtensions = {
  '.mp3',
  '.flac',
  '.wav',
  '.aac',
  '.m4a',
  '.opus',
  '.ogg',
};

bool isAudioPath(String path) =>
    _audioExtensions.contains(p.windows.extension(path).toLowerCase());
