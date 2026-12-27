import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' show ReplayGain;

import '../../domain/crossfade.dart';
import '../../domain/playback_state.dart';
import '../files/local_audio_resources.dart';
import 'mix_input.dart';

typedef MixOptions = ({Crossfade fade, double rate, ReplayGain gain});
typedef MixTarget = ({
  int token,
  PlaybackTrack track,
  bool continuous,
  bool manual,
  ReplayGain gain,
});

/// A block never straddles the equal-gain point. [cursor] is the position
/// in the displayed source of its first frame, not the decoder's read head.
typedef MixBlock = ({
  int token,
  int cursor,
  int length,
  int? blending,
  bool overlapping,
  Float32List samples,
});

/// A pull-driven two-input mixer. It never decides which song comes next.
/// Runs entirely in the audio worker, at a single pre-speed sample rate.
final class PlaybackMixer {
  PlaybackMixer(
    PlaybackTrack track,
    Duration start,
    this._options,
    this._reject,
  ) : _current = MixInput(
        token: 0,
        track: track,
        start: start,
        gain: _options.gain,
      );

  static const blockFrames = 960;
  final void Function(int) _reject;
  MixOptions _options;
  MixInput _current;
  MixInput? _incoming;
  MixTarget? _target;
  MixTarget? _following;
  _Envelope? _fade;
  final _clock = Stopwatch()..start();
  final _waiting = MixWait();

  bool get ended => _current.exhausted && _target == null;
  int get bufferedFrames => _current.available + (_incoming?.available ?? 0);

  void configure(MixOptions options) {
    if (_fade case final envelope? when options.rate != _options.rate) {
      final elapsed = _incoming!.cursor;
      final quarter =
          math.min(_current.length, _incoming!.length) ~/
          Crossfade.minTrackToFadeRatio;
      final remaining = math.min(
        quarter - elapsed,
        _current.length - _current.cursor,
      );
      envelope.retime(options.rate / _options.rate, remaining);
    }
    if (_options.gain != options.gain) {
      final current = _fade?.crossed == true ? _incoming! : _current;
      current.setReplayGain(options.gain);
    }
    _options = options;
  }

  void prepare(int displayed, MixTarget? next) {
    if (_current.token != displayed) {
      if (_incoming?.token == displayed) {
        // The old tail is still rendering after the visible handoff.
        _following = next;
        if (next?.manual == true) _fade?.finishSoon(blockFrames);
      }
      return;
    }
    if (_target?.token != next?.token) {
      _incoming?.close();
      _incoming = null;
      _waiting.reset();
      _fade = null;
    } else if (next != null) {
      if (next.manual) _fade?.finishSoon(_skipFrames);
      if (next.gain != _target?.gain) _incoming?.setReplayGain(next.gain);
    }
    _target = next;
    if (next?.manual == true) _preload();
  }

  int get _skipFrames => mixFrames(Crossfade.manualDuration * _options.rate);

  int _overlap(int incomingLength) {
    final target = _target!;
    // A manual switch was accepted while fades were enabled. Honor it even
    // if the switch is turned off before the incoming decoder is ready.
    final fade = target.manual ? const Crossfade(enabled: true) : _options.fade;
    return mixFrames(
      fade.overlap(
        outgoing: mixTime(_current.length),
        incoming: mixTime(incomingLength),
        rate: _options.rate,
        continuous: target.continuous,
        manual: target.manual,
      ),
    );
  }

  void _dropCandidate() {
    final target = _target;
    _target = null;
    _incoming?.close();
    _incoming = null;
    _fade = null;
    _waiting.reset();
    if (target != null) _reject(target.token);
  }

  /// Look far enough ahead to locate the *decoded* end, even with inaccurate
  /// container duration. This also reserves time to open the next decoder.
  int get _lookAhead {
    final target = _target;
    final lead = (mixRate * _options.rate).ceil();
    if (target == null) return blockFrames * 2;
    final limit = _overlap(_current.length);
    if (!target.manual &&
        _current.length > 0 &&
        _current.length - _current.cursor > limit + 2 * lead) {
      // Far from a transition, do not queue several seconds with the old
      // ReplayGain mode or retain the entire tail of every short file.
      return blockFrames * 2;
    }
    return limit + lead;
  }

  bool _preload() {
    final target = _target;
    if (target == null || _fade != null) return false;
    if (!target.manual &&
        !_current.ended &&
        (_current.length == 0 ||
            _current.length - _current.cursor >
                _lookAhead + (mixRate * _options.rate).ceil())) {
      return false;
    }
    try {
      if (_incoming == null && !canPrepareAudio()) {
        _dropCandidate();
        return false;
      }
      final other = _incoming ??= MixInput(
        token: target.token,
        track: target.track,
        gain: target.gain,
      );
      // A duration tag can outlive the actual audio. Verify enough decoded
      // frames to honour the short-track cap even for a truncated input.
      final declared = other.length == 0 ? _current.length : other.length;
      final need = math.max(
        _overlap(declared) * Crossfade.minTrackToFadeRatio,
        blockFrames * 2,
      );
      other.fill(need);
      if (!other.ended && other.available < need) return true;
      if (other.exhausted) _dropCandidate();
    } catch (_) {
      // Leave the outgoing source untouched. The session owns retry and skip.
      _dropCandidate();
    }
    return false;
  }

  /// Read a bounded batch without advancing either cursor. Only a pending
  /// seam needs another poll before the output asks for the next block.
  bool readAhead() {
    final ahead = _lookAhead;
    _current.fill(ahead);
    return _preload() ||
        (_incoming != null &&
            _fade == null &&
            !_current.ended &&
            _current.available < ahead);
  }

  bool _canWait(Duration? outputLead) => _waiting.canWait(
    now: _clock.elapsed,
    outputLead: outputLead,
    manual: _target!.manual,
    buffered: bufferedFrames,
  );

  MixBlock? pull({required Duration? outputLead}) {
    readAhead();
    var n = math.min(_current.available, blockFrames);
    final other = _incoming;
    if (other != null && _fade != null) {
      // A ReplayGain edit can replace either decoder mid-envelope. Resume
      // from the next unrendered frame of both inputs, never from an old block.
      other.fill(blockFrames);
      if (other.exhausted) {
        if (_fade!.crossed) throw const FormatException('Incomplete input');
        _dropCandidate();
        return pull(outputLead: outputLead);
      }
      if (_current.exhausted) {
        _promote();
        return pull(outputLead: outputLead);
      }
      n = math.min(n, other.available);
      if (n == 0) return null;
    }
    if (other != null &&
        _fade == null &&
        _target!.manual &&
        !other.ended &&
        other.available <
            math.max(
              1,
              Crossfade.minTrackToFadeRatio * _overlap(other.length),
            )) {
      if (_canWait(outputLead)) return null;
    }
    if (other != null && _fade == null && !_target!.manual) {
      final planned = _overlap(
        other.length > 0 ? other.length : _current.length,
      );
      final spare = _current.available - planned;
      if (spare > 0) {
        n = math.min(n, spare);
        _waiting.reset();
      } else if (!_current.ended ||
          (!other.ended &&
              other.available <
                  math.max(1, Crossfade.minTrackToFadeRatio * planned))) {
        if (_canWait(outputLead)) return null;
      }
    }
    if (other != null && _fade == null && other.available > 0) {
      final manual = _target!.manual;
      final overlap = _overlap(other.available);
      final remaining = _current.available;
      if (remaining == 0 && _current.ended) {
        _promote();
        return pull(outputLead: outputLead);
      }
      if (!manual && remaining > overlap) {
        n = math.min(n, remaining - overlap);
      } else if ((manual || _current.ended) &&
          overlap > 1 &&
          remaining > 1 &&
          (other.available >= overlap || other.ended)) {
        // A change of rate near the end can leave a shorter tail.
        _fade = _Envelope(
          math.min(remaining, math.min(overlap, other.available)),
        );
      }
    }
    if (n == 0 && _current.ended && _target != null) {
      // Try the candidate without waiting on an unreadable file at EOF.
      if (other == null || other.available == 0) _dropCandidate();
    }
    if (n == 0) return null;
    final envelope = _fade;
    final showIncoming = envelope?.crossed == true;
    final visible = showIncoming ? other! : _current;
    final cursor = visible.cursor;
    final length = visible.length;
    final blending = envelope != null && !showIncoming ? other!.token : null;
    if (envelope != null) n = math.min(n, envelope.untilBoundary);
    final samples = Float32List(n * 2);
    _current.copyTo(samples);
    if (envelope != null) {
      final entering = Float32List(n * 2);
      other!.copyTo(entering);
      envelope.apply(samples, entering);
      if (envelope.finished) _promote();
    }
    return (
      token: visible.token,
      cursor: cursor,
      length: length,
      blending: blending,
      overlapping: envelope != null,
      samples: samples,
    );
  }

  void _promote() {
    _current.close();
    _current = _incoming!;
    _incoming = null;
    _fade = null;
    _target = _following;
    _following = null;
    _waiting.reset();
  }

  void close() {
    try {
      _current.close();
    } finally {
      _incoming?.close();
    }
  }
}

/// Only a running output consumes its reserve. During preroll or pause,
/// small decoder reads can take longer than the entire live buffer.
final class MixWait {
  Duration? _since;
  bool _live = false;
  int _buffered = 0;

  void reset() => _since = null;

  /// A null [outputLead] means preroll or pause. A running sink may have
  /// no provable lead left, even though its normal buffers are still full.
  bool canWait({
    required Duration now,
    required Duration? outputLead,
    required bool manual,
    required int buffered,
  }) {
    final live = outputLead != null;
    if (live != _live || (!live && buffered > _buffered)) _since = now;
    _live = live;
    _buffered = buffered;
    final elapsed = now - (_since ??= now);
    if (outputLead == null) return elapsed < MixInput.stallTimeout;
    if (manual) return elapsed < const Duration(milliseconds: 60);
    // mpv can pull a burst after a seek. Use that extra time to verify
    // both tails, leaving the same 60 ms margin as the normal 180 ms queue.
    return elapsed < const Duration(milliseconds: 120) ||
        (outputLead > const Duration(milliseconds: 60) &&
            elapsed < MixInput.stallTimeout);
  }
}

final class _Envelope {
  _Envelope(this._frames);

  int _frames;
  int _at = 0;
  double _start = 0;
  bool get finished => _at >= _frames;
  int get _pivot => (((.5 - _start) / (1 - _start)) * _frames).ceil();
  bool get crossed => _at >= _pivot;
  int get untilBoundary => (crossed ? _frames : _pivot) - _at;

  // Next shortens the remaining envelope from its current gain. Never rewind
  // the incoming source, even when it has not yet become the displayed song.
  void finishSoon(int frames) {
    if (_frames - _at > frames) _resize(frames);
  }

  void retime(double rateRatio, int available) {
    final target = ((_frames - _at) * rateRatio).round();
    _resize(math.max(1, math.min(target, available)));
  }

  void _resize(int frames) {
    _start += (1 - _start) * _at / _frames;
    _at = 0;
    _frames = frames;
  }

  void apply(Float32List tail, Float32List head) {
    final step = (1 - _start) * math.pi / (2 * _frames);
    for (var i = 0; i < tail.length; i += 2) {
      final angle = _start * math.pi / 2 + (_at + .5) * step;
      final a = math.cos(angle);
      final b = math.sin(angle);
      tail[i] = tail[i] * a + head[i] * b;
      tail[i + 1] = tail[i + 1] * a + head[i + 1] * b;
      _at++;
    }
  }
}
