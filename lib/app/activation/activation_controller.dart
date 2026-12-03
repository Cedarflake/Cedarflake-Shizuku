import 'package:path/path.dart' as p;

import '../../features/playback/application/playback_controller.dart';
import '../../features/playback/domain/playback_state.dart';

class ActivationRequest {
  const ActivationRequest(this.arguments, {required this.workingDirectory});

  final List<String> arguments;
  final String workingDirectory;

  String? get audioPath {
    const extensions = {
      '.mp3',
      '.flac',
      '.wav',
      '.aac',
      '.m4a',
      '.opus',
      '.ogg',
    };
    for (final argument in arguments.reversed) {
      if (argument.isEmpty ||
          argument.length > 32767 ||
          argument.contains('\u0000') ||
          argument.startsWith('-')) {
        continue;
      }
      var path = argument;
      if (argument.startsWith('file:')) {
        try {
          path = Uri.parse(argument).toFilePath(windows: true);
        } on FormatException {
          continue;
        } on UnsupportedError {
          continue;
        }
      } else if (argument.contains('://')) {
        continue;
      }
      if (!extensions.contains(p.windows.extension(path).toLowerCase())) {
        continue;
      }
      if (!p.windows.isAbsolute(path)) {
        if (!p.windows.isAbsolute(workingDirectory) || path.contains(':')) {
          continue;
        }
        path = p.windows.join(workingDirectory, path);
      }
      return p.windows.normalize(path);
    }
    return null;
  }
}

class ActivationController {
  ActivationController({required this.playback, required this.activateWindow});

  final PlaybackController playback;
  final void Function() activateWindow;
  bool _disposed = false;

  Future<void> open(ActivationRequest request) async {
    if (_disposed || playback.isRetiring) return;
    activateWindow();
    final path = request.audioPath;
    if (path == null) return;
    await playback.playTrack(
      PlaybackTrack(path: path, title: p.windows.basename(path)),
    );
  }

  void dispose() => _disposed = true;
}
