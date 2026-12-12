import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../playback/application/wave_calibration_session.dart';
import '../../playback/domain/wave_calibration.dart';
import '../../playback/presentation/playback_seek_track.dart';

class WaveSyncDialog extends StatefulWidget {
  const WaveSyncDialog({required this.session, required this.save, super.key});

  final WaveCalibrationSession session;
  final bool Function() save;

  @override
  State<WaveSyncDialog> createState() => _WaveSyncDialogState();
}

class _WaveSyncDialogState extends State<WaveSyncDialog> {
  WaveCalibrationSession get session => widget.session;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    session.addListener(_changed);
  }

  void _changed() {
    if (session.closed) {
      if (ModalRoute.isCurrentOf(context) == true) Navigator.of(context).pop();
      return;
    }
    setState(() => _saveFailed = false);
  }

  void _save() {
    if (widget.save()) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saveFailed = true);
    }
  }

  @override
  void dispose() {
    session.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tapping = session.tapping;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final issue = _saveFailed
        ? s.waveSaveError
        : switch (session.issue) {
            CalibrationIssue.muted => s.waveMuted,
            CalibrationIssue.unavailable => s.waveUnavailable,
            CalibrationIssue.inconsistent => s.waveInconsistent,
            null => null,
          };
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 480),
      insetPadding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tapping ? s.waveFollow : s.waveSync,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Symbols.headphones_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    session.device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 21),
            if (issue != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    issue,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: _saveFailed
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            AnimatedSwitcher(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [
                  for (final child in previous)
                    ExcludeFocus(
                      child: IgnorePointer(
                        child: ExcludeSemantics(child: child),
                      ),
                    ),
                  ?current,
                ],
              ),
              child: tapping
                  ? _TapPanel(session: session)
                  : _FinePanel(session: session, save: _save),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinePanel extends StatelessWidget {
  const _FinePanel({required this.session, required this.save});

  final WaveCalibrationSession session;
  final VoidCallback save;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final ms = session.delayMs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            child: Row(
              children: [
                FilledButton.tonalIcon(
                  onPressed: session.busy ? null : session.togglePreview,
                  icon: Icon(
                    session.playing
                        ? Symbols.pause_rounded
                        : Symbols.play_arrow_rounded,
                    fill: 1,
                    size: 20,
                  ),
                  label: Text(
                    session.playing ? s.wavePausePreview : s.wavePreview,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: _WavePreview(session)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(s.waveDelayLabel, style: theme.textTheme.bodyLarge),
            const SizedBox(width: 10),
            Text(
              s.waveMilliseconds(ms),
              style: theme.textTheme.titleLarge?.copyWith(
                color: c.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            IconButton(
              onPressed: ms == 0 ? null : () => session.adjust(0),
              icon: const Icon(Symbols.restart_alt_rounded, size: 22),
              tooltip: s.waveReset,
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              onPressed: ms == 0 ? null : () => session.adjust(ms - 5),
              icon: const Icon(Symbols.remove_rounded),
              tooltip: s.waveEarlier,
            ),
            Expanded(
              child: Semantics(
                label: s.waveDelayLabel,
                child: Slider(
                  value: ms.toDouble(),
                  max: maxWaveDelayMs.toDouble(),
                  label: s.waveMilliseconds(ms),
                  semanticFormatterCallback: (v) =>
                      s.waveMilliseconds(v.round()),
                  onChanged: (v) => session.adjust(v.round()),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ),
            IconButton(
              onPressed: ms == maxWaveDelayMs
                  ? null
                  : () => session.adjust(ms + 5),
              icon: const Icon(Symbols.add_rounded),
              tooltip: s.waveLater,
            ),
          ],
        ),
        const SizedBox(height: 12),
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            TextButton.icon(
              onPressed: session.busy ? null : session.followBeat,
              icon: const Icon(Symbols.touch_app_rounded, size: 20),
              label: Text(s.waveFollow),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(s.waveCancel),
                ),
                const SizedBox(width: 6),
                FilledButton(onPressed: save, child: Text(s.waveSave)),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _WavePreview extends StatelessWidget {
  const _WavePreview(this.session);

  final WaveCalibrationSession session;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          child: Transform.translate(
            offset: const Offset(0, -PlaybackSeekTrack.verticalOffset),
            child: SliderTheme(
              data: SliderTheme.of(context)
                  .copyWith(thumbShape: SliderComponentShape.noThumb),
              child: ValueListenableBuilder(
                valueListenable: session.position,
                builder: (context, time, _) => PlaybackSeekTrack(
                  playing: session.playing && !session.busy,
                  position: time,
                  delay: Duration(milliseconds: session.delayMs),
                  kicks: CalibrationRhythm.kicks,
                  child: Slider(
                    padding: EdgeInsets.zero,
                    value: 1,
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TapPanel extends StatefulWidget {
  const _TapPanel({required this.session});
  final WaveCalibrationSession session;
  @override
  State<_TapPanel> createState() => _TapPanelState();
}

class _TapPanelState extends State<_TapPanel> {
  Duration? _pressed;
  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(s.waveTapHint, style: theme.textTheme.bodyLarge),
            ),
            const SizedBox(width: 10),
            Text(
              s.waveProgress(session.taps, BeatSamples.target),
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 17),
        Focus(
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event.logicalKey != LogicalKeyboardKey.space) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent) session.tap();
            return KeyEventResult.handled;
          },
          child: Listener(
            onPointerDown: (_) => _pressed = session.samplePosition,
            onPointerCancel: (_) => _pressed = null,
            child: FilledButton.tonal(
              onPressed: session.busy
                  ? null
                  : () {
                      session.tap(_pressed);
                      _pressed = null;
                    },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(137),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Symbols.touch_app_rounded, size: 38, weight: 300),
                  const SizedBox(height: 8),
                  Text(s.waveTap),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: session.busy ? null : session.followBeat,
              icon: const Icon(Symbols.replay_rounded, size: 19),
              label: Text(s.waveRestart),
            ),
            TextButton(onPressed: session.back, child: Text(s.waveBack)),
          ],
        ),
      ],
    );
  }
}
