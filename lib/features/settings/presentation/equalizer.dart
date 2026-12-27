import 'package:flutter/foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/domain/equalizer.dart';
import '../../playback/domain/equalizer_response.dart';
import 'equalizer_bands.dart';
import 'equalizer_presets.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';
import 'settings_subpage.dart';

Future<void> showEqualizerDialog(
  BuildContext context, {
  required ValueListenable<EqualizerSettings> settings,
  required ValueChanged<EqualizerSettings> onChanged,
  required ValueListenable<String?> outputId,
}) => showDialog<void>(
  context: context,
  animationStyle:
      MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.reduceMotionOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: (_) => Dialog(
    key: const ValueKey('equalizer-dialog'),
    constraints: const BoxConstraints(maxWidth: 560),
    insetPadding: const EdgeInsets.all(16),
    child: SingleChildScrollView(
      padding: ShizukuScrollBehavior.contentPadding(
        horizontal: 24,
        top: 16,
        bottom: 16,
      ),
      child: _Editor(
        bandHeight: (MediaQuery.sizeOf(context).height * .29).clamp(
          150.0,
          200.0,
        ),
        settings: settings,
        outputId: outputId,
        onChanged: onChanged,
      ),
    ),
  ),
);

class EqualizerPage extends StatelessWidget {
  const EqualizerPage({
    super.key,
    required this.onBack,
    required this.sampleRate,
    required this.settings,
    required this.onChanged,
    required this.outputId,
  });

  final VoidCallback onBack;
  final ValueListenable<int> sampleRate;
  final ValueListenable<EqualizerSettings> settings;
  final ValueChanged<EqualizerSettings> onChanged;
  final ValueListenable<String?> outputId;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildContent);

  Widget _buildContent(BuildContext context, BoxConstraints viewport) {
    // On short windows let the footer scroll below the fold, while keeping
    // the entire gain range and frequency labels visible together.
    final editorHeight = viewport.maxHeight - kToolbarHeight;
    final minimum = (editorHeight - 120).clamp(160.0, 232.0);
    final bandHeight = (editorHeight - 192).clamp(minimum, 500.0);
    return SettingsSubpage(
      key: const PageStorageKey('equalizer-settings'),
      title: AppLocalizations.of(context).r8Equalizer,
      onBack: onBack,
      child: _Editor(
        bandHeight: bandHeight,
        settings: settings,
        outputId: outputId,
        onChanged: onChanged,
        sampleRate: sampleRate,
      ),
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.bandHeight,
    required this.settings,
    required this.outputId,
    required this.onChanged,
    this.sampleRate,
  });

  final double bandHeight;
  final ValueListenable<EqualizerSettings> settings;
  final ValueChanged<EqualizerSettings> onChanged;
  final ValueListenable<String?> outputId;
  final ValueListenable<int>? sampleRate;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([settings, outputId]),
    builder: (context, _) {
      final state = settings.value;
      final device = outputId.value;
      final profile = state.profileFor(device);
      final strings = AppLocalizations.of(context);
      final theme = Theme.of(context);
      final sourceRate = sampleRate;
      final quick = sourceRate == null;
      void change(EqualizerProfile next) =>
          onChanged(settings.value.update(device, next));
      final editor = Column(
        key: ValueKey((state.rememberByDevice, device)),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              final narrow =
                  bounds.maxWidth < MediaQuery.textScalerOf(context).scale(350);
              final enable = Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  Flexible(
                    child: Text(
                      quick ? strings.r8Equalizer : strings.r8EqEnable,
                      style: quick
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.titleMedium,
                    ),
                  ),
                  Semantics(
                    label: strings.r8EqEnable,
                    child: Switch(
                      key: const ValueKey('equalizer-enabled'),
                      value: profile.enabled,
                      onChanged: (enabled) =>
                          change(profile.copyWith(enabled: enabled)),
                    ),
                  ),
                ],
              );
              final presets = SettingsChoiceButton<String>(
                buttonKey: const ValueKey('equalizer-preset'),
                label: strings.r8EqPreset,
                value: profile.selection,
                labels: presetLabels(strings, state),
                onSelected: (id) =>
                    onChanged(settings.value.select(device, id)),
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [enable, presets],
                );
              }
              return Row(
                spacing: 8,
                children: [
                  enable,
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: presets,
                    ),
                  ),
                ],
              );
            },
          ),
          EqualizerBands(
            height: bandHeight,
            gains: profile.gains,
            range: profile.bandRange,
            onAdjust: (index, gain) =>
                change(settings.value.profileFor(device).adjust(index, gain)),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => change(profile.reset()),
                child: Text(strings.r8EqReset),
              ),
              if (quick)
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(strings.done),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: () =>
                      saveEqualizerPreset(context, settings, onChanged, device),
                  icon: const Icon(Symbols.save_as_rounded),
                  label: Text(strings.r8EqSaveAs),
                ),
            ],
          ),
        ],
      );
      if (sourceRate == null) return editor;
      final dark = theme.brightness == Brightness.dark;
      final paper = dark ? const Color(0xff1d3634) : const Color(0xffcef3e8);
      final accent = dark
          ? AfterglowTone.sea.surface(context)
          : const Color(0xff0c5146);
      const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 8);
      final titleStyle = theme.textTheme.bodyLarge?.copyWith(
        fontWeight: FontWeight.w600,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          Theme(
            data: theme.copyWith(
              colorScheme: theme.colorScheme.copyWith(
                primary: accent,
                onPrimary: paper,
                secondaryContainer: Color.lerp(paper, accent, .18),
                onSecondaryContainer: accent,
              ),
              sliderTheme: theme.sliderTheme.copyWith(thumbColor: accent),
            ),
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: paper,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(26),
                  topRight: Radius.circular(26),
                  bottomLeft: Radius.circular(26),
                  bottomRight: Radius.circular(12),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 16,
                ),
                child: editor,
              ),
            ),
          ),
          SettingsSection(
            title: strings.r8EqAdvanced,
            children: [
              SwitchListTile(
                key: const ValueKey('eq-extended-range'),
                contentPadding: padding,
                minLeadingWidth: 24,
                horizontalTitleGap: 20,
                secondary: const Icon(Symbols.expand_rounded),
                title: Text(strings.r8EqRange, style: titleStyle),
                subtitle: Text(
                  profile.needsExtendedRange
                      ? strings.r8EqRangeRequired
                      : '±${profile.bandRange.round()} dB',
                ),
                value: profile.bandRange == EqualizerProfile.limit,
                onChanged: profile.needsExtendedRange
                    ? null
                    : (enabled) =>
                          change(profile.copyWith(extendedRange: enabled)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final stacked =
                        bounds.maxWidth <
                        MediaQuery.textScalerOf(context).scale(400);
                    final label = Text(strings.r8EqPreamp, style: titleStyle);
                    final control = Row(
                      spacing: 12,
                      children: [
                        if (!stacked) ...[
                          const Icon(Symbols.volume_up_rounded),
                          label,
                        ],
                        Expanded(
                          child: GainSlider(
                            key: ValueKey(('equalizer-preamp', device)),
                            value: profile.preamp,
                            label: strings.r8EqPreamp,
                            onChanged: (gain) =>
                                change(profile.copyWith(preamp: gain)),
                          ),
                        ),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(64),
                          child: Text(
                            '${signedGain(profile.preamp)} dB',
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                    );
                    return stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [label, control],
                          )
                        : control;
                  },
                ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: sourceRate,
                builder: (context, hz, _) => SwitchListTile(
                  key: const ValueKey('eq-auto-preamp'),
                  contentPadding: padding,
                  minLeadingWidth: 24,
                  horizontalTitleGap: 20,
                  secondary: const Icon(Symbols.tune_rounded),
                  title: Text(strings.r8EqAutoPreamp, style: titleStyle),
                  subtitle: profile.autoPreamp
                      ? Text(
                          strings.r8EqCompensation(
                            signedGain(profile.compensation(hz)),
                          ),
                        )
                      : null,
                  value: profile.autoPreamp,
                  onChanged: (enabled) =>
                      change(profile.copyWith(autoPreamp: enabled)),
                ),
              ),
              SwitchListTile(
                contentPadding: padding,
                minLeadingWidth: 24,
                horizontalTitleGap: 20,
                secondary: const Icon(Symbols.shield_rounded),
                title: Text(strings.r8EqProtect, style: titleStyle),
                value: profile.clippingProtection,
                onChanged: (enabled) =>
                    change(profile.copyWith(clippingProtection: enabled)),
              ),
              SwitchListTile(
                contentPadding: padding,
                minLeadingWidth: 24,
                horizontalTitleGap: 20,
                secondary: const Icon(Symbols.devices_rounded),
                title: Text(strings.r8EqByDevice, style: titleStyle),
                value: state.rememberByDevice,
                onChanged: (enabled) =>
                    onChanged(settings.value.remember(enabled)),
              ),
            ],
          ),
          if (state.presets.isNotEmpty)
            SavedEqualizerPresets(
              settings: settings,
              onChanged: onChanged,
              device: device,
            ),
        ],
      );
    },
  );
}
