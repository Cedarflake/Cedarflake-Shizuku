import 'package:path/path.dart' as p;

import '../../audio/audio_file.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/domain/playback_state.dart';

class ActivationRequest {
  const ActivationRequest(this.arguments, {required this.workingDirectory});

  final List<String> arguments;
  final String workingDirectory;

  String? get audioPath {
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
          final uri = Uri.parse(argument);
          if (uri.host.isNotEmpty || uri.hasQuery || uri.hasFragment) continue;
          path = uri.toFilePath();
        } on FormatException {
          continue;
        } on UnsupportedError {
          continue;
        }
      } else if (argument.contains('://')) {
        continue;
      }
      if (!isAudioPath(path) ||
          path.contains('\u0000') ||
          (p.style == p.Style.posix &&
              (path.startsWith('//') || path.startsWith(r'\')))) {
        continue;
      }
      if (!p.isAbsolute(path)) {
        if (!p.isAbsolute(workingDirectory) || path.contains(':')) {
          continue;
        }
        path = p.join(workingDirectory, path);
      }
      return p.normalize(path);
    }
    return null;
  }
}

class ActivationController {
  ActivationController({
    required this.session,
    required this.activateWindow,
    this.beforeExternal,
  });

  final PlaybackSession session;
  final void Function() activateWindow;
  final void Function()? beforeExternal;
  bool _disposed = false;

  Future<void> open(ActivationRequest request) => openBatch([request]);

  Future<void> openBatch(List<ActivationRequest> requests) async {
    if (_disposed || session.isRetiring || requests.isEmpty) return;
    activateWindow();
    // Later focus requests preserve the last file in the batch.
    final path = requests.reversed
        .map((request) => request.audioPath)
        .nonNulls
        .firstOrNull;
    if (path == null) return;
    beforeExternal?.call();
    await session.playTrack(
      PlaybackTrack(path: path, title: p.basename(path)),
      temporary: true,
    );
  }

  void dispose() => _disposed = true;
}
