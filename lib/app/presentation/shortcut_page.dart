import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show DragToMoveArea;

import '../../features/settings/presentation/settings_section.dart';
import '../../l10n/app_localizations.dart';
import '../desktop/desktop_settings.dart';
import '../window/window_frame.dart';
import 'shizuku_layout.dart';
import 'shizuku_scroll_behavior.dart';

class ShortcutPage extends StatefulWidget {
  const ShortcutPage({super.key, required this.settings});
  final DesktopSettings settings;

  @override
  State<ShortcutPage> createState() => _ShortcutPageState();
}

class _ShortcutPageState extends State<ShortcutPage> {
  DesktopCommand? _recording;
  String? _error;
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: _cancel);
  }

  void _stopRecording() {
    if (widget.settings.onRecorded == _assign) {
      widget.settings.onRecorded = null;
    }
  }

  void _cancel() {
    _stopRecording();
    if (_recording == null && _error == null) return;
    setState(() {
      _recording = null;
      _error = null;
    });
  }

  void _start(DesktopCommand command) {
    if (command == _recording) return _cancel();
    setState(() {
      _recording = command;
      _error = null;
    });
    widget.settings.onRecorded = _assign;
    _focus.requestFocus();
  }

  void _assign(String? key) {
    final command = _recording;
    if (command == null) return;
    final s = AppLocalizations.of(context);
    final error = widget.settings.assign(command, key);
    if (error == null) return _cancel();
    setState(
      () => _error = switch (error) {
        BindingError.duplicate => s.keyDuplicate,
        BindingError.unavailable => s.keyOccupied,
        BindingError.save => s.behaviorSaveError,
      },
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_recording == null) {
        Navigator.of(context).maybePop();
      } else {
        _cancel();
      }
      return KeyEventResult.handled;
    }
    if (_recording == null) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _assign(null);
    } else if (!const [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.altRight,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
    ].contains(key)) {
      final keyboard = HardwareKeyboard.instance;
      final token = _keyToken(key);
      if (token == null ||
          keyboard.isMetaPressed ||
          (!keyboard.isControlPressed && !keyboard.isAltPressed) ||
          (keyboard.isAltPressed && token == 'F4')) {
        setState(() => _error = AppLocalizations.of(context).keyInvalid);
      } else {
        _assign(
          [
            if (keyboard.isControlPressed) 'Ctrl',
            if (keyboard.isAltPressed) 'Alt',
            if (keyboard.isShiftPressed) 'Shift',
            token,
          ].join('+'),
        );
      }
    }
    return KeyEventResult.handled;
  }

  String? _keyToken(LogicalKeyboardKey key) {
    final label = key.keyLabel.toUpperCase();
    if (RegExp(r'^([A-Z0-9]|F([1-9]|1[013-9]|2[0-4]))$').hasMatch(label)) {
      return label;
    }
    return {
      LogicalKeyboardKey.space: 'Space',
      LogicalKeyboardKey.arrowLeft: 'Left',
      LogicalKeyboardKey.arrowRight: 'Right',
      LogicalKeyboardKey.arrowUp: 'Up',
      LogicalKeyboardKey.arrowDown: 'Down',
      LogicalKeyboardKey.home: 'Home',
      LogicalKeyboardKey.end: 'End',
      LogicalKeyboardKey.pageUp: 'PageUp',
      LogicalKeyboardKey.pageDown: 'PageDown',
      LogicalKeyboardKey.minus: '-',
      LogicalKeyboardKey.equal: '=',
      LogicalKeyboardKey.comma: ',',
      LogicalKeyboardKey.period: '.',
    }[key];
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final settings = widget.settings;
    final native =
        context.findAncestorWidgetOfExactType<WindowFrame>()?.nativeRegions ??
        false;
    final labels = {
      DesktopCommand.togglePlay: (Symbols.play_pause_rounded, s.togglePlayback),
      DesktopCommand.previous: (Symbols.skip_previous_rounded, s.previousTrack),
      DesktopCommand.next: (Symbols.skip_next_rounded, s.nextTrack),
      DesktopCommand.volumeUp: (Symbols.volume_up_rounded, s.volumeLouder),
      DesktopCommand.volumeDown: (Symbols.volume_down_rounded, s.volumeQuieter),
      DesktopCommand.toggleWindow: (
        Symbols.desktop_windows_rounded,
        s.toggleWindow,
      ),
    };
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onFocusChange: (focused) {
        if (!focused) _cancel();
      },
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: BackButton(
            onPressed: () {
              _cancel();
              Navigator.of(context).pop();
            },
          ),
          title: Text(s.globalShortcuts),
          flexibleSpace: native
              ? Padding(
                  padding: const EdgeInsets.only(
                    left: kToolbarHeight,
                    right: windowControlsWidth,
                  ),
                  child: DragToMoveArea(child: const SizedBox.expand()),
                )
              : null,
        ),
        body: ListView(
          padding: ShizukuScrollBehavior.contentPadding(
            horizontal: 32,
            top: 20,
            bottom: 36,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error ??
                            (_recording == null
                                ? s.globalShortcutHelp
                                : s.keyRecordHelp),
                        style: _error == null
                            ? null
                            : TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SettingsSection(
                      title: s.globalShortcutActions,
                      children: [
                        for (final command in DesktopCommand.values)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 6,
                            ),
                            leading: Icon(labels[command]!.$1),
                            title: Text(labels[command]!.$2),
                            subtitle: settings.unavailable(command)
                                ? Text(s.keyOccupied)
                                : null,
                            trailing: FilledButton.tonal(
                              key: ValueKey('bind-${command.name}'),
                              onPressed: () => _start(command),
                              child: Text(
                                _recording == command
                                    ? s.recordShortcut
                                    : settings
                                              .binding(command)
                                              ?.replaceAll('+', ' + ') ??
                                          s.keyUnset,
                              ),
                            ),
                            onTap: () => _start(command),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: !settings.hasBindings
                            ? null
                            : () {
                                _cancel();
                                final saved = settings.clear();
                                setState(
                                  () => _error = saved
                                      ? null
                                      : s.behaviorSaveError,
                                );
                              },
                        child: Text(s.clearShortcuts),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _stopRecording();
    _lifecycle.dispose();
    _focus.dispose();
    super.dispose();
  }
}
