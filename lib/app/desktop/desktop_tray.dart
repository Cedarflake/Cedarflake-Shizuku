import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:path/path.dart' as p;

import '../../features/playback/application/listening/listening_controller.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../l10n/app_localizations.dart';

final class DesktopTray {
  DesktopTray(
    this._session,
    this._listening,
    this._locale, {
    required VoidCallback show,
    required VoidCallback exit,
  }) {
    try {
      if (!native.TrayManager.instance.isSupported()) return;
      final image = _image = native.Image.fromFile(
        p.join(
          Platform.isMacOS
              ? p.join(
                  p.dirname(p.dirname(Platform.resolvedExecutable)),
                  'Frameworks',
                  'App.framework',
                  'Resources',
                )
              : p.join(p.dirname(Platform.resolvedExecutable), 'data'),
          'flutter_assets',
          'assets',
          'branding',
          'shizuku.png',
        ),
      );
      final menu = _menu = native.Menu.create();
      final tray = _tray = native.TrayIcon.create();
      if (image == null || tray == null || menu == null) return;
      _open = _add(_strings.trayOpen, show);
      menu.addSeparator();
      _previous = _add(_strings.previousTrack, _session.previous);
      _toggle = _add(_strings.play, _session.toggleOrRetry);
      _next = _add(_strings.nextTrack, _session.next);
      menu.addSeparator();
      _exit = _add(_strings.trayExit, exit);
      tray.icon = image;
      tray.setContextMenu(menu);
      tray.setContextMenuTrigger(native.ContextMenuTrigger.rightClicked);
      _click = tray.addListener((event) {
        if (!_disposed && event is native.TrayIconClickedEvent) show();
      });
      _refresh();
      if (!tray.setVisible(true)) return;
      _locale.addListener(_updateLanguage);
      _session.addListener(_refresh);
      _listening.addListener(_refresh);
      _session.playback.controls.addListener(_refresh);
      _ready = true;
    } catch (error) {
      debugPrint('Could not initialize the desktop tray: $error');
    } finally {
      if (!_ready) dispose();
    }
  }

  final PlaybackSession _session;
  final ListeningController _listening;
  final ValueListenable<Locale> _locale;
  late AppLocalizations _strings = lookupAppLocalizations(_locale.value);
  native.Menu? _menu;
  native.TrayIcon? _tray;
  native.Image? _image;
  int? _click;
  late final native.MenuItem _open, _previous, _toggle, _next, _exit;
  final _items = <native.MenuItem, int>{};
  bool _ready = false;
  bool _disposed = false;
  String? _tooltip;

  bool get available => _ready && (_tray?.isVisible() ?? false);

  native.MenuItem _add(String label, VoidCallback action) {
    final item = native.MenuItem.createWithLabelAndType(
      label,
      native.MenuItemType.normal,
    );
    if (item == null) throw StateError('Could not create a tray menu item.');
    _items[item] = item.addListener((event) {
      if (!_disposed && event is native.MenuItemClickedEvent) action();
    });
    _menu!.addItem(item);
    return item;
  }

  @visibleForTesting
  ({String? tooltip, List<String?> labels}) get nativeText => (
    tooltip: _tray?.getTooltip(),
    labels: [for (final item in _items.keys) item.label],
  );

  void _updateLanguage() {
    _strings = lookupAppLocalizations(_locale.value);
    _open.label = _strings.trayOpen;
    _previous.label = _strings.previousTrack;
    _next.label = _strings.nextTrack;
    _exit.label = _strings.trayExit;
    _refresh();
  }

  void _refresh() {
    final state = _session.playback.snapshot;
    final track = state.track;
    final details = _listening.details;
    final artist = details.artist ?? track?.artist;
    final playing = state.playWhenReady;
    final canToggle =
        !_session.snapshot.loading &&
        (state.canControl || state.failure != null);
    final toggle = state.failure != null
        ? _strings.retry
        : playing
        ? _strings.pause
        : _strings.play;
    if (_toggle.label != toggle) _toggle.label = toggle;
    if (_toggle.isEnabled != canToggle) _toggle.isEnabled = canToggle;
    if (_next.isEnabled != _session.canNext) _next.isEnabled = _session.canNext;
    if (_previous.isEnabled != _session.canPrevious) {
      _previous.isEnabled = _session.canPrevious;
    }
    final status = switch (state.phase) {
      PlaybackPhase.loading => _strings.loadingTrack,
      PlaybackPhase.failed => _strings.audioPlaybackFailed,
      PlaybackPhase.completed => _strings.trayCompleted,
      _ => playing ? _strings.nowPlaying : _strings.trayPaused,
    };
    final text = track == null
        ? _strings.appName
        : [
            status,
            details.title ?? track.title,
            if (artist != null && artist.isNotEmpty) artist,
          ].join(' · ');
    if (text == _tooltip) return;
    _tooltip = text;
    final end =
        text.length > 126 &&
            text.codeUnitAt(125) >= 0xd800 &&
            text.codeUnitAt(125) <= 0xdbff
        ? 125
        : 126;
    _tray?.setTooltip(text.length > 127 ? '${text.substring(0, end)}…' : text);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_ready) {
      _ready = false;
      _locale.removeListener(_updateLanguage);
      _session.removeListener(_refresh);
      _listening.removeListener(_refresh);
      _session.playback.controls.removeListener(_refresh);
    }
    if (_click case final id?) _tray?.removeListener(id);
    _tray?.setVisible(false);
    _tray?.setContextMenu(null);
    _tray?.dispose();
    _menu?.dispose();
    for (final item in _items.entries) {
      item.key.removeListener(item.value);
      item.key.dispose();
    }
    _items.clear();
    _image?.dispose();
  }
}
