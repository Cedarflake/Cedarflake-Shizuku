import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/playback_controller.dart';

class PlaybackVolumeControl extends StatefulWidget {
  const PlaybackVolumeControl({
    required this.controller,
    this.compact = false,
    super.key,
  });

  final PlaybackController controller;
  final bool compact;

  @override
  State<PlaybackVolumeControl> createState() => _PlaybackVolumeControlState();
}

class _PlaybackVolumeControlState extends State<PlaybackVolumeControl> {
  final _buttonFocus = FocusNode();
  static const _panelWidth = 280.0;
  static const _horizontalPadding = 16.0;
  static const _verticalPadding = 8.0;
  static const _controlHeight = 48.0;
  static const _anchorGap = 8.0;

  @override
  void dispose() {
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller.controls,
    builder: (context, _) {
      if (!widget.compact) return _VolumeSlider(controller: widget.controller);
      return MenuAnchor(
        childFocusNode: _buttonFocus,
        style: const MenuStyle(
          alignment: AlignmentDirectional.topEnd,
          mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.basic),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(
              horizontal: _horizontalPadding,
              vertical: _verticalPadding,
            ),
          ),
        ),
        alignmentOffset: const Offset(
          -_panelWidth,
          -(_controlHeight + _verticalPadding * 2 + _anchorGap),
        ),
        menuChildren: [
          SizedBox(
            key: const ValueKey('volume-popover'),
            width: _panelWidth - _horizontalPadding * 2,
            height: _controlHeight,
            child: _VolumeSlider(
              controller: widget.controller,
              showValue: true,
            ),
          ),
        ],
        builder: (context, menu, child) => IconButton(
          key: const ValueKey('volume-settings'),
          focusNode: _buttonFocus,
          tooltip: AppLocalizations.of(context).volume,
          onPressed: widget.controller.isRetiring
              ? null
              : () => menu.isOpen ? menu.close() : menu.open(),
          icon: Icon(
            widget.controller.snapshot.volume == 0
                ? Symbols.volume_off_rounded
                : Symbols.volume_up_rounded,
          ),
        ),
      );
    },
  );
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.controller, this.showValue = false});
  final PlaybackController controller;
  final bool showValue;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.controls,
    builder: (context, _) {
      final value = controller.snapshot.volume;
      return Row(
        children: [
          IconButton(
            key: const ValueKey('mute-volume'),
            tooltip: value == 0
                ? AppLocalizations.of(context).unmute
                : AppLocalizations.of(context).mute,
            onPressed: controller.isRetiring ? null : controller.toggleMute,
            icon: Icon(
              value == 0
                  ? Symbols.volume_off_rounded
                  : Symbols.volume_up_rounded,
            ),
          ),
          Expanded(
            child: Semantics(
              container: true,
              child: Slider(
                key: const ValueKey('playback-volume'),
                padding: const EdgeInsetsDirectional.only(start: 8, end: 20),
                autofocus: showValue,
                value: value,
                label: '${(value * 100).round()}%',
                semanticFormatterCallback: (value) =>
                    '${AppLocalizations.of(context).volume} ${(value * 100).round()}%',
                onChanged: controller.isRetiring ? null : controller.setVolume,
              ),
            ),
          ),
          if (showValue)
            ExcludeSemantics(
              child: Text(
                '${(value * 100).round()}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
        ],
      );
    },
  );
}
