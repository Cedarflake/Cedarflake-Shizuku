import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/dialog_section.dart';
import '../../../l10n/app_localizations.dart';
import '../application/appearance_controller.dart';
import '../domain/appearance_preferences.dart';
import 'appearance_scope.dart';
import 'lyric_typography.dart';
import 'settings_choice_button.dart';

Map<LyricFont, String> lyricFontLabels(AppLocalizations strings) => {
  LyricFont.inherit: strings.r7FontFollow,
  LyricFont.yahei: strings.r7FontYahei,
  LyricFont.dengxian: strings.r7FontDengxian,
  LyricFont.simsun: strings.r7FontSimsun,
  LyricFont.kaiti: strings.r7FontKaiti,
};

Future<void> showLyricStyleDialog(BuildContext context) async {
  final controller = AppearanceScope.of(context);
  if (controller == null) return;
  await showDialog<void>(
    context: context,
    animationStyle:
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => LyricSettingsDialog(controller: controller),
  );
}

class LyricSettingsDialog extends StatefulWidget {
  const LyricSettingsDialog({
    super.key,
    required this.controller,
    this.timing,
    this.onResetTiming,
  }) : assert(controller != null || timing != null);

  final AppearanceController? controller;
  final Widget? timing;
  final VoidCallback? onResetTiming;

  @override
  State<LyricSettingsDialog> createState() => _LyricSettingsDialogState();
}

class _LyricSettingsDialogState extends State<LyricSettingsDialog>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)
    ..addListener(_selectTab);
  bool _timing = false;
  void _selectTab() {
    final timing = _tabs.index == 1;
    if (timing != _timing) setState(() => _timing = timing);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  late LyricStyle _style =
      widget.controller?.lyrics ?? defaultAppearance.lyrics;
  bool _saveFailed = false;

  void _apply(LyricStyle value) {
    final saved = widget.controller!.setLyrics(value);
    setState(() {
      _style = value;
      _saveFailed = !saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).height < 668;
    final sections = widget.timing != null && widget.controller != null;
    final timing = widget.controller == null || (sections && _timing);
    void close() => Navigator.of(context).pop();
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 480),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 24,
          vertical: compact ? 8 : 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.timing == null
                        ? strings.r7LyricStyle
                        : strings.lyricsSettings,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: strings.closeWindow,
                  onPressed: close,
                  icon: const Icon(Symbols.close_rounded),
                ),
              ],
            ),
            if (sections)
              TabBar(
                controller: _tabs,
                tabs: [
                  Tab(text: strings.lyricStyleTab),
                  Tab(text: strings.lyricTimingTab),
                ],
              ),
            SizedBox(height: compact ? 6 : 12),
            Flexible(
              child: DialogSection(
                section: timing,
                child: SingleChildScrollView(
                  key: ValueKey(timing),
                  child: timing
                      ? widget.timing
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Preview(style: _style, compact: compact),
                            if (!compact) const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(strings.r7Font),
                                SettingsChoiceButton<LyricFont>(
                                  buttonKey: const ValueKey('lyric-font'),
                                  label: strings.r7Font,
                                  value: _style.font,
                                  labels: lyricFontLabels(strings),
                                  onSelected: (font) =>
                                      _apply(_style.copyWith(font: font)),
                                ),
                              ],
                            ),
                            _slider(
                              label: strings.r7FontSize,
                              value: _style.size,
                              min: 18,
                              max: 40,
                              update: (v) => _style.copyWith(size: v),
                            ),
                            _slider(
                              label: strings.r7FontWeight,
                              value: _style.weight,
                              min: 400,
                              max: 800,
                              step: 100,
                              update: (v) => _style.copyWith(weight: v),
                            ),
                            _slider(
                              label: strings.r7LineSpacing,
                              value: _style.spacingTenths,
                              min: 12,
                              max: 24,
                              decimals: true,
                              update: (v) => _style.copyWith(spacingTenths: v),
                            ),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(strings.r7Alignment),
                                SegmentedButton<LyricAlignment>(
                                  showSelectedIcon: false,
                                  segments: [
                                    ButtonSegment(
                                      value: LyricAlignment.left,
                                      tooltip: strings.r7AlignLeft,
                                      icon: const Icon(
                                        Symbols.format_align_left_rounded,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: LyricAlignment.center,
                                      tooltip: strings.r7AlignCenter,
                                      icon: const Icon(
                                        Symbols.format_align_center_rounded,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: LyricAlignment.right,
                                      tooltip: strings.r7AlignRight,
                                      icon: const Icon(
                                        Symbols.format_align_right_rounded,
                                      ),
                                    ),
                                  ],
                                  selected: {_style.alignment},
                                  onSelectionChanged: (selection) => _apply(
                                    _style.copyWith(
                                      alignment: selection.single,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            ),
            if (_saveFailed && !timing)
              Row(
                children: [
                  Expanded(child: Text(strings.r7AppearanceSaveFailed)),
                  TextButton(
                    onPressed: () => _apply(_style),
                    child: Text(strings.retry),
                  ),
                ],
              ),
            SizedBox(height: compact ? 6 : 12),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              children: [
                if (timing)
                  TextButton(
                    onPressed: widget.onResetTiming,
                    child: Text(strings.lyricsResetOffset),
                  )
                else
                  TextButton(
                    onPressed: () => _apply(defaultAppearance.lyrics),
                    child: Text(
                      widget.timing == null
                          ? strings.r7ResetLyricStyle
                          : strings.resetLyricAppearance,
                    ),
                  ),
                FilledButton(onPressed: close, child: Text(strings.done)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider({
    required String label,
    required int value,
    required int min,
    required int max,
    required LyricStyle Function(int) update,
    int step = 1,
    bool decimals = false,
  }) {
    String format(double input) =>
        decimals ? (input / 10).toStringAsFixed(1) : input.round().toString();
    final output = format(value.toDouble());
    return Row(
      children: [
        Text(label),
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
              label: label,
              child: Slider(
                value: value.toDouble(),
                min: min.toDouble(),
                max: max.toDouble(),
                divisions: (max - min) ~/ step,
                label: output,
                semanticFormatterCallback: format,
                onChanged: (v) => setState(() => _style = update(v.round())),
                onChangeEnd: (v) => _apply(update(v.round())),
              ),
            ),
          ),
        ),
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(32),
          child: Text(output, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.style, required this.compact});

  final LyricStyle style;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = style.textStyle(theme, fontSize: 14, active: false);
    final current = style.textStyle(
      theme,
      fontSize: (style.size * .72).clamp(15.0, 26.0).toDouble(),
    );
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 104 : 164),
      padding: EdgeInsets.symmetric(vertical: compact ? 6 : 12, horizontal: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: (style.spacing - 1) * 9,
        children: [
          if (!compact)
            Text(
              strings.r7PreviewBefore,
              style: muted,
              textAlign: style.textAlign,
            ),
          Text(
            strings.r7PreviewActive,
            style: current,
            textAlign: style.textAlign,
          ),
          Text(
            strings.r7PreviewAfter,
            style: muted,
            textAlign: style.textAlign,
          ),
        ],
      ),
    );
  }
}
