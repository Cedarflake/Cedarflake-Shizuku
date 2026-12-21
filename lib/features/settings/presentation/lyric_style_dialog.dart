import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_scroll_behavior.dart';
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
    builder: (_) => LyricStyleDialog(controller: controller),
  );
}

class LyricSettingsDialog extends StatelessWidget {
  const LyricSettingsDialog({
    required this.title,
    required this.width,
    required this.resetLabel,
    required this.onReset,
    required this.child,
    super.key,
  });

  final String title;
  final double width;
  final String resetLabel;
  final VoidCallback? onReset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final compact = MediaQuery.sizeOf(context).height < 668;
    const side = EdgeInsets.symmetric(horizontal: 24);
    void close() => Navigator.of(context).pop();
    return Dialog(
      constraints: BoxConstraints(maxWidth: width),
      insetPadding: const EdgeInsets.all(16),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: side,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: strings.closeWindow,
                    onPressed: close,
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 6 : 16),
            Flexible(
              child: SingleChildScrollView(
                padding: ShizukuScrollBehavior.contentPadding(horizontal: 24),
                child: child,
              ),
            ),
            SizedBox(height: compact ? 6 : 16),
            Padding(
              padding: side,
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(onPressed: onReset, child: Text(resetLabel)),
                  FilledButton(onPressed: close, child: Text(strings.done)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LyricStyleDialog extends StatefulWidget {
  const LyricStyleDialog({
    super.key,
    required this.controller,
    this.playback,
    this.plainText,
  }) : assert(playback == null || plainText == null);

  final LyricController? playback;
  final String? plainText;

  final AppearanceController controller;

  @override
  State<LyricStyleDialog> createState() => _LyricStyleDialogState();
}

class _LyricStyleDialogState extends State<LyricStyleDialog> {
  late LyricStyle _style = widget.controller.lyrics;
  bool _saveFailed = false;
  LyricController? _example;
  String? _exampleLocale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.playback != null || widget.plainText != null) return;
    final s = AppLocalizations.of(context);
    if (s.localeName == _exampleLocale) return;
    _exampleLocale = s.localeName;
    (_example ??= LyricController())
      ..load(
        '[00:00.00]${s.r7PreviewBefore}\n[00:04.00]${s.r7PreviewActive}\n[00:08.00]${s.r7PreviewAfter}',
      )
      ..setPosition(const Duration(seconds: 4));
  }

  @override
  void dispose() {
    _example?.dispose();
    super.dispose();
  }

  void _apply(LyricStyle value) {
    final saved = widget.controller.setLyrics(value);
    setState(() {
      _style = value;
      _saveFailed = !saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 800;
    return LyricSettingsDialog(
      title: strings.r7LyricStyle,
      width: wide ? 840 : 640,
      resetLabel: strings.r7ResetLyricStyle,
      onReset: () => _apply(defaultAppearance.lyrics),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stylePage(strings, wide: wide, compact: !wide && size.height < 668),
          if (_saveFailed)
            Row(
              children: [
                Expanded(child: Text(strings.r7AppearanceSaveFailed)),
                TextButton(
                  onPressed: () => _apply(_style),
                  child: Text(strings.retry),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stylePage(
    AppLocalizations strings, {
    required bool wide,
    required bool compact,
  }) {
    final preview = _Preview(
      style: _style,
      controller: widget.playback ?? _example,
      plainText: widget.plainText,
      height: wide
          ? (MediaQuery.sizeOf(context).height - 260).clamp(240.0, 320.0)
          : compact
          ? 168
          : 220,
    );
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: wide ? 10 : 0,
      children: [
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
              onSelected: (font) => _apply(_style.copyWith(font: font)),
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
                  icon: const Icon(Symbols.format_align_left_rounded),
                ),
                ButtonSegment(
                  value: LyricAlignment.center,
                  tooltip: strings.r7AlignCenter,
                  icon: const Icon(Symbols.format_align_center_rounded),
                ),
                ButtonSegment(
                  value: LyricAlignment.right,
                  tooltip: strings.r7AlignRight,
                  icon: const Icon(Symbols.format_align_right_rounded),
                ),
              ],
              selected: {_style.alignment},
              onSelectionChanged: (selection) =>
                  _apply(_style.copyWith(alignment: selection.single)),
            ),
          ],
        ),
      ],
    );
    if (wide) {
      return Row(
        spacing: 24,
        children: [
          Expanded(child: preview),
          Expanded(child: controls),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [preview, if (!compact) const SizedBox(height: 8), controls],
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
  const _Preview({
    required this.style,
    required this.controller,
    required this.plainText,
    required this.height,
  });

  final LyricStyle style;
  final LyricController? controller;
  final String? plainText;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
    ),
    child: IgnorePointer(
      child: controller != null
          ? ScrollConfiguration(
              behavior: const ShizukuScrollBehavior(showScrollbars: false),
              child: LyricView(
                controller: controller!,
                preset: style.timedPreset(context).copyWith(interactive: false),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    plainText!,
                    textAlign: style.textAlign,
                    style: style.plainStyle(context),
                    overflow: TextOverflow.fade,
                  ),
                ),
              ),
            ),
    ),
  );
}
