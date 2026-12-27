import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/adapters/mix/mix_worker.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mix/playback_mixer.dart';
import 'package:cedarflake_shizuku/features/playback/domain/crossfade.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' show ReplayGain;
import 'package:path/path.dart' as p;

import '../../../support/silent_wav.dart';

// Offline channel markers only. An output device must never receive these.
Future<PlaybackTrack> _marker(Directory root, {required bool left}) async {
  final rate = left ? 48000 : 44100;
  final length = left ? 4 : 2;
  final bytes = silentWav(seconds: length, sampleRate: rate, channels: 2);
  final data = ByteData.sublistView(bytes);
  for (var offset = left ? 44 : 46; offset < bytes.length; offset += 4) {
    data.setInt16(offset, 8192, Endian.little);
  }
  final name = left ? 'a.wav' : 'b.wav';
  final file = await File(p.join(root.path, name)).writeAsBytes(bytes);
  return PlaybackTrack(path: file.path, title: name);
}

void main() {
  test('slow preroll and pause do not spend the live output reserve', () {
    for (final manual in [false, true]) {
      final wait = MixWait();
      bool pending(int ms, int buffered, {bool live = false}) => wait.canWait(
        now: Duration(milliseconds: ms),
        outputLead: live ? Duration.zero : null,
        manual: manual,
        buffered: buffered,
      );

      expect(pending(0, 1024), isTrue);
      expect(pending(152, 190464), isTrue);
      expect(pending(5000, 190464), isTrue);
      expect(pending(5152, 190464), isFalse);

      // Progress must not renew the live deadline while the sink drains.
      final limit = manual ? 60 : 120;
      expect(pending(6000, 190464, live: true), isTrue);
      expect(pending(6000 + limit - 1, 190976, live: true), isTrue);
      expect(pending(6000 + limit, 191488, live: true), isFalse);
      expect(pending(6300, 191488), isTrue);
      expect(pending(7000, 191488, live: true), isTrue);
      wait.reset();
      expect(pending(7200, 191488, live: true), isTrue);
    }
  });

  test('a seek burst gives only automatic fades extra preparation time', () {
    for (final manual in [false, true]) {
      final wait = MixWait();
      // The output has accepted 580 ms before the decoder reaches the fade.
      bool pending(int ms, int decoded) => wait.canWait(
        now: Duration(milliseconds: ms),
        outputLead: Duration(milliseconds: 580 - ms),
        manual: manual,
        buffered: decoded,
      );

      expect(pending(100, 32768), isTrue);
      expect(pending(160, 49152), !manual);
      expect(pending(350, 104448), !manual);
      expect(pending(519, 190464), !manual);
      expect(pending(520, 191488), isFalse);
      expect(pending(620, 191744), isFalse);
    }
  });

  test('a seek into the fade lead-in keeps the full common overlap', () async {
    final temporary = await Directory.systemTemp.createTemp('shizuku-seam-');
    addTearDown(() => temporary.delete(recursive: true));
    final root = await temporary.resolveSymbolicLinks();
    final a = await File(p.join(root, 'a.wav')).writeAsBytes(silentImaWave());
    final b = await File(p.join(root, 'b.wav'))
        .writeAsBytes(silentWav(seconds: 4, sampleRate: 44100));
    final worker = await MixWorker.open(
      PlaybackTrack(path: a.path, title: 'A'),
      const Duration(milliseconds: 2500),
      (fade: const Crossfade(enabled: true), rate: 1.0, gain: ReplayGain.no),
      (id) => fail('Unexpected rejection of occurrence $id'),
    );
    addTearDown(worker.close);
    worker.prepare(0, (
      token: 1,
      track: PlaybackTrack(path: b.path, title: 'B'),
      continuous: false,
      manual: false,
      gain: ReplayGain.no,
    ));

    // Consume at decoder speed, without waiting for a hardware clock.
    var overlapBeforeHandoff = 0;
    while (true) {
      final block = await worker.read();
      if (block == null) fail('Playback stopped before handoff');
      if (block.token == 1) {
        expect(block.cursor, 24000);
        expect(overlapBeforeHandoff, block.cursor);
        break;
      }
      if (block.blending != null) {
        overlapBeforeHandoff += block.samples.length ~/ 2;
      }
    }
  });

  test('switching off preserves the active overlap and joins the next song without one', () async {
    final temporary = await Directory.systemTemp.createTemp('shizuku-fades-');
    final root = Directory(await temporary.resolveSymbolicLinks());
    addTearDown(() => root.delete(recursive: true));
    final a = await _marker(root, left: true);
    final b = await _marker(root, left: false);
    final worker = await MixWorker.open(a, Duration.zero, (
      fade: const Crossfade(enabled: true),
      rate: 1.0,
      gain: ReplayGain.no,
    ), (id) => fail('Unexpected rejection of occurrence $id'));
    addTearDown(worker.close);
    void prepare(int token, PlaybackTrack track) => worker.prepare(token, (
      token: token + 1,
      track: track,
      continuous: false,
      manual: false,
      gain: ReplayGain.no,
    ));
    prepare(0, b);
    var total = 0;
    var mixed = 0;
    var disabled = false;
    final pivots = <(int, int)>[];
    while (true) {
      final block = await worker.read();
      if (block == null) break;
      if (block.token != pivots.length) {
        pivots.add((total, block.cursor));
        if (block.token == 1) prepare(1, a);
      }
      for (var i = 0; i < block.samples.length; i += 2) {
        if (block.samples[i] > 0 && block.samples[i + 1] > 0) mixed++;
      }
      total += block.samples.length ~/ 2;
      if (!disabled && mixed >= 4800) {
        disabled = true;
        worker.configure((
          fade: const Crossfade(),
          rate: 1.0,
          gain: ReplayGain.no,
        ));
      }
      if (total > 480000) fail('Unbounded read');
    }
    expect(pivots, [(180000, 12000), (264000, 0)]);
    expect(mixed, 24000);
    expect(total, 456000);
  });

  for (final (reason, continuous, slowDown) in [
    ('continuous entries preserve every decoded frame', true, false),
    (
      'different sample rates share an equal-power overlap and one pivot',
      false,
      false,
    ),
    (
      'slowing down during the overlap preserves the remaining listening time',
      false,
      true,
    ),
  ]) {
    test(reason, () async {
      final temporary = await Directory.systemTemp.createTemp(
        'shizuku-markers-',
      );
      final root = Directory(await temporary.resolveSymbolicLinks());
      addTearDown(() => root.delete(recursive: true));
      final a = await _marker(root, left: true);
      final b = await _marker(root, left: false);
      final worker = await MixWorker.open(a, Duration.zero, (
        fade: const Crossfade(enabled: true),
        rate: 1.0,
        gain: ReplayGain.no,
      ), (id) => fail('Unexpected rejection of occurrence $id'));
      addTearDown(worker.close);
      worker.prepare(0, (
        token: 1,
        track: b,
        continuous: continuous,
        manual: false,
        gain: ReplayGain.no,
      ));
      var total = 0;
      var mixed = 0;
      int? changedAt;
      var worst = 0.0;
      (int, int)? handoff;
      while (true) {
        final block = await worker.read();
        if (block == null) break;
        if (block.token == 1) handoff ??= (total, block.cursor);
        final samples = block.samples;
        for (var i = 0; i < samples.length; i += 2) {
          final l = samples[i];
          final r = samples[i + 1];
          if (l > 0 && r > 0) mixed++;
          worst = math.max(worst, (l * l + r * r - .0625).abs());
        }
        if (slowDown && mixed >= 4800 && changedAt == null) {
          changedAt = mixed;
          worker.configure((
            fade: const Crossfade(enabled: true),
            rate: .5,
            gain: ReplayGain.no,
          ));
        }
        total += samples.length ~/ 2;
        if (total > 6 * 48000) fail('Unbounded read');
      }
      // Two seconds cap the overlap at 0.5 s. The audible cursor
      // changes 0.25 s into B. Resampling must not add a gap or a click.
      if (slowDown) {
        final normal = changedAt!;
        expect(normal + (mixed - normal) * 2, closeTo(24000, 1));
        expect(total, 264000);
      } else {
        expect(total, continuous ? 288000 : 264000);
        expect(mixed, continuous ? 0 : 24000);
        expect(handoff, continuous ? (192000, 0) : (180000, 12000));
      }
      expect(worst, lessThan(.0001));
    });
  }
}
