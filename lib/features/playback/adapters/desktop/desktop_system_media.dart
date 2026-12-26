import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../../../audio/local_exchange.dart';
import '../../application/system_media_binding.dart';
import '../../domain/playback_queue.dart';

/// Player.setMediaSession also acts on commands itself. Use only the plugin's
/// transport so that desktop and the in-app controls drive the same queue.
class DesktopSystemMedia implements SystemMedia {
  DesktopSystemMedia({bool hotRestartCleanup = true}) {
    if (kDebugMode && hotRestartCleanup) {
      // The plugin's first initialization after a hot restart clears the old
      // VM's session. Run it before publishing a paused restore. This sets up
      // the orphan tracker without creating a player or opening a device.
      mpv.MpvAudioKit.ensureInitialized();
    }
  }

  final _channel = mpv.MediaSessionChannel(propagateErrors: true);
  StreamSubscription<mpv.MediaSessionCommand>? _commands;
  mpv.MediaSessionMetadataSnapshot? _metadata;
  bool _unsupported = false;
  String? _previewPath;
  mpv.CoverArt? _preview;

  @override
  Future<void> publish(
    SystemMediaState state, {
    required ValueChanged<SystemMediaCommand> onCommand,
    required bool Function() isCurrent,
  }) async {
    if (_unsupported) return;
    // Prefer a small library thumbnail to repeatedly sending large original
    // artwork through the platform channel. External files use listening data.
    if (_previewPath != state.artworkPath) {
      final path = state.artworkPath;
      final preview = path == null ? null : await _readPreview(path);
      if (!isCurrent()) return;
      _previewPath = path;
      _preview = preview;
    }
    final embedded = state.artwork;
    final previous = _metadata?.artwork;
    final artwork =
        _preview ??
        (identical(previous?.bytes, embedded) ? previous : _cover(embedded));
    final metadata = mpv.MediaSessionMetadataSnapshot(
      title: state.title,
      artist: state.artist,
      album: state.album,
      duration: state.duration,
      artwork: artwork,
    );
    final playback = mpv.MediaSessionPlaybackSnapshot(
      playing: state.playing,
      actualPlaying: state.actualPlaying,
      seek: state.seek,
      position: state.position,
      rate: state.rate,
      seekable: state.seekable,
      loop: switch (state.repeat) {
        PlaybackRepeatMode.off => mpv.Loop.off,
        PlaybackRepeatMode.one => mpv.Loop.file,
        PlaybackRepeatMode.all => mpv.Loop.playlist,
      },
      shuffle: state.shuffle,
      buffering: state.buffering,
      hasPrevious: state.hasPrevious,
      hasNext: state.hasNext,
    );
    if (_commands == null) {
      final enabled = await _channel.enable(
        session: const mpv.MediaSession(appName: 'Shizuku'),
        metadata: metadata,
        playback: playback,
      );
      if (!enabled) {
        _unsupported = true;
        return;
      }
      _commands = _channel.commandStream.listen((event) {
        final command = _translate(event);
        if (command != null) onCommand(command);
      }, onError: (Object error) => debugPrint('System media command: $error'));
      _metadata = metadata;
      return;
    }
    if (_metadata != metadata) {
      await _channel.updateMetadata(metadata);
      _metadata = metadata;
    }
    if (isCurrent()) await _channel.updatePlayback(playback);
  }

  @override
  Future<void> clear() async {
    final commands = _commands;
    _commands = null;
    _metadata = null;
    _previewPath = null;
    _preview = null;
    if (commands == null) return;
    try {
      await commands.cancel();
    } finally {
      await _channel.disable();
    }
  }
}

SystemMediaCommand? _translate(
  mpv.MediaSessionCommand event,
) => switch (event) {
  mpv.MediaSessionCommandPlay() => SystemMediaAction.play,
  mpv.MediaSessionCommandPause() => SystemMediaAction.pause,
  mpv.MediaSessionCommandPlayPause() => SystemMediaAction.toggle,
  mpv.MediaSessionCommandNext() => SystemMediaAction.next,
  mpv.MediaSessionCommandPrevious() => SystemMediaAction.previous,
  mpv.MediaSessionCommandSetPlaybackRate(:final rate) => SystemMediaRate(rate),
  mpv.MediaSessionCommandSeekTo(:final position) => SystemMediaSeek(position),
  mpv.MediaSessionCommandSeekBy(:final offset) => SystemMediaSeekBy(offset),
  _ => null,
};

mpv.CoverArt? _cover(Uint8List? bytes) {
  if (bytes == null || bytes.isEmpty) return null;
  return mpv.CoverArt(
    bytes: bytes,
    mimeType: bytes.first == 0x89 ? 'image/png' : 'image/jpeg',
  );
}

Future<mpv.CoverArt?> _readPreview(String path) => Isolate.run(() {
  try {
    return _cover(readLocalBytes(path, limit: 256 * 1024));
  } catch (_) {
    return null;
  }
}, debugName: 'system-media-cover');
