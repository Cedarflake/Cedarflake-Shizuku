import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/application/audio/playback_audio.dart';
import '../../playback/domain/crossfade.dart';
import '../../playback/domain/equalizer.dart';
import 'equalizer_presets.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';

class PlaybackPreferences extends StatelessWidget {
  const PlaybackPreferences({
    required this.audio,
    required this.openEqualizer,
    required this.equalizerFocus,
    super.key,
  });

  final PlaybackAudio audio;
  final VoidCallback openEqualizer;
  final FocusNode equalizerFocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) {
      final s = AppLocalizations.of(context);
      final fade = audio.crossfade;
      final reduced =
          MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.reduceMotionOf(context);
      final options = SettingsSection(
        children: [
          if (fade.enabled) _fadeDuration(context, fade),
          _pitch(context),
          SettingsRow(
            icon: Symbols.volume_up_rounded,
            title: s.loudnessMode,
            subtitle: Text(s.loudnessHelp),
            trailing: SettingsChoiceButton<LoudnessMode>(
              buttonKey: const ValueKey('loudness-mode'),
              label: s.loudnessMode,
              value: audio.loudness,
              labels: {
                LoudnessMode.off: s.loudnessOff,
                LoudnessMode.automatic: s.loudnessAuto,
                LoudnessMode.track: s.loudnessTrack,
                LoudnessMode.album: s.loudnessAlbum,
              },
              onSelected: audio.setLoudness,
            ),
          ),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          LayoutBuilder(builder: _instruments),
          if (reduced)
            options
          else
            AnimatedSize(
              alignment: AlignmentDirectional.topStart,
              duration: Durations.medium1,
              curve: Easing.standard,
              child: options,
            ),
        ],
      );
    },
  );

  Widget _instruments(BuildContext context, BoxConstraints bounds) {
    final s = AppLocalizations.of(context);
    final fade = audio.crossfade;
    final settings = audio.equalizer.value;
    final profile = settings.profileFor(audio.outputId.value);
    final preset = presetLabels(s, settings)[profile.selection] ?? s.r8EqCustom;
    final width = bounds.maxWidth;
    final sideBySide =
        width >=
        MediaQuery.textScalerOf(context).scale(switch (s.localeName) {
          'zh' => 310,
          'ja' => 408,
          _ => 356,
        });
    final artHeight = !sideBySide || width > 510
        ? 120.0
        : width > 400
        ? 90.0
        : 67.0;

    Widget preview(
      String label,
      CustomPainter painter, {
      bool expand = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        SizedBox(
          height: artHeight,
          child: AnimatedScale(
            scale: expand ? 1.025 : 1,
            duration:
                MediaQuery.disableAnimationsOf(context) ||
                    MediaQuery.reduceMotionOf(context)
                ? Duration.zero
                : Durations.medium3,
            child: FittedBox(
              child: CustomPaint(size: const Size(254, 136), painter: painter),
            ),
          ),
        ),
      ],
    );

    final eq = SettingsInstrument(
      key: const ValueKey('open-equalizer'),
      title: s.r8Equalizer,
      focusNode: equalizerFocus,
      tone: AfterglowTone.sea,
      borderRadius: const BorderRadius.all(Radius.circular(29))
          .copyWith(bottomRight: const Radius.circular(12)),
      onTap: openEqualizer,
      builder: (hovering) => preview(
        profile.enabled ? preset : s.settingsEqualizerOff,
        _EqualizerPrint(profile, AfterglowTone.sea.surface(context)),
        expand: hovering,
      ),
    );
    const tone = AfterglowTone.melon;
    final transition = SettingsInstrument(
      title: s.crossfadeTitle,
      tone: tone,
      borderRadius: const BorderRadius.all(Radius.circular(29))
          .copyWith(bottomLeft: const Radius.circular(12)),
      control: Switch(
        key: const ValueKey('crossfade-enabled'),
        value: fade.enabled,
        activeTrackColor: tone.ink,
        activeThumbColor: tone.surface(context),
        inactiveTrackColor: tone.surface(context),
        inactiveThumbColor: tone.ink,
        trackOutlineColor: WidgetStatePropertyAll(tone.ink),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onChanged: (value) => audio.setCrossfade(enabled: value),
      ),
      onTap: () => audio.setCrossfade(enabled: !fade.enabled),
      builder: (_) => preview(
        fade.enabled ? s.collectionSeconds(fade.seconds) : s.settingsGapless,
        _CrossfadePrint(fade),
      ),
    );
    if (!sideBySide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [eq, transition],
      );
    }
    return Row(
      spacing: width > 510 ? 8 : 5,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: eq),
        Expanded(child: transition),
      ],
    );
  }

  Widget _pitch(BuildContext context) {
    final s = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return SettingsRow(
      icon: Symbols.speed_rounded,
      title: s.playbackPitch,
      stackBelow: s.localeName == 'en' ? 650 : 530,
      trailing: SegmentedButton<bool>(
        key: const ValueKey('playback-pitch'),
        segments: [
          ButtonSegment(
            value: true,
            label: Text(s.preservePitch),
            tooltip: s.preservePitchHelp,
          ),
          ButtonSegment(
            value: false,
            label: Text(s.followRate),
            tooltip: s.followRateHelp,
          ),
        ],
        selectedIcon: const Icon(Symbols.check_rounded),
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.primary,
          selectedForegroundColor: colors.onPrimary,
          backgroundColor: colors.surfaceContainerHighest,
          foregroundColor: colors.onSurface,
          iconSize: 17,
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        ),
        selected: {audio.preservePitch},
        onSelectionChanged: (selection) =>
            audio.setPreservePitch(selection.single),
      ),
    );
  }

  Widget _fadeDuration(BuildContext context, Crossfade fade) {
    final s = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final stacked =
              bounds.maxWidth < MediaQuery.textScalerOf(context).scale(340);
          final title = Text(
            s.crossfadeDuration,
            style: Theme.of(context).textTheme.titleSmall,
          );
          final slider = Row(
            children: [
              if (!stacked) ...[title, const SizedBox(width: 16)],
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 16,
                    thumbSize: const WidgetStateProperty<Size?>.fromMap({
                      WidgetState.pressed: Size(2, 32),
                      WidgetState.any: Size(4, 32),
                    }),
                  ),
                  child: Semantics(
                    label: s.crossfadeDuration,
                    child: Slider(
                      key: const ValueKey('crossfade-duration'),
                      padding: const EdgeInsetsDirectional.only(end: 16),
                      min: Crossfade.minSeconds.toDouble(),
                      max: Crossfade.maxSeconds.toDouble(),
                      divisions: Crossfade.maxSeconds - Crossfade.minSeconds,
                      value: fade.seconds.toDouble(),
                      semanticFormatterCallback: (value) =>
                          s.collectionSeconds(value.round()),
                      onChanged: (value) =>
                          audio.setCrossfade(seconds: value.round()),
                    ),
                  ),
                ),
              ),
              Text(s.collectionSeconds(fade.seconds)),
            ],
          );
          return ValueListenableBuilder<bool>(
            valueListenable: audio.crossfadePending,
            child: slider,
            builder: (context, pending, control) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked) title,
                control!,
                if (pending)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      s.crossfadePending,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EqualizerPrint extends CustomPainter {
  const _EqualizerPrint(this.profile, this.paper);
  final EqualizerProfile profile;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = AfterglowTone.sea.ink;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (final (index, gain) in profile.gains.indexed) {
      final x = 19.0 + 24 * index;
      final y = 67 - 49 * gain / profile.bandRange;
      final bottom = Offset(x, 119);
      canvas.drawLine(
        Offset(x, 16),
        bottom,
        paint
          ..strokeWidth = 15
          ..color = ink.withValues(alpha: .14),
      );
      canvas.drawLine(Offset(x, y), bottom, paint..color = ink);
      final left = Offset(x - 9, y);
      final right = Offset(x + 9, y);
      canvas.drawLine(
        left,
        right,
        paint
          ..strokeWidth = 12
          ..color = paper,
      );
      canvas.drawLine(
        left,
        right,
        paint
          ..strokeWidth = 5.5
          ..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_EqualizerPrint oldDelegate) =>
      profile != oldDelegate.profile || paper != oldDelegate.paper;
}

class _CrossfadePrint extends CustomPainter {
  const _CrossfadePrint(this.fade);
  final Crossfade fade;

  @override
  void paint(Canvas canvas, Size size) {
    const tone = AfterglowTone.melon;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.3;
    final reach = fade.enabled ? 7 + fade.seconds * 5.2 : 0.0;
    for (var i = 0; i < 32; i++) {
      final x = 7 + 7.73 * i;
      final blend = reach == 0
          ? (i < 16 ? 1.0 : 0.0)
          : ((125 + reach - x) / (reach * 2)).clamp(0.0, 1.0);
      final outgoing =
          (32 + 11 * math.cos(i * .59) + 15 * math.sin(i * .9)) * blend;
      final incoming = (40 + 13 * math.sin(i * 1.4)) * (1 - blend);
      if (outgoing > 0) {
        canvas.drawLine(
          Offset(x, 68 - outgoing),
          Offset(x, 68 + outgoing),
          paint..color = tone.ink,
        );
      }
      if (incoming > 0) {
        canvas.drawLine(
          Offset(x, 68 - incoming),
          Offset(x, 68 + incoming),
          paint..color = tone.accent,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CrossfadePrint oldDelegate) => fade != oldDelegate.fade;
}
