import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import '../../features/library/application/library_controller.dart';
import '../../features/playback/application/listening_controller.dart';
import '../../features/playback/application/playback_session.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../l10n/app_localizations.dart';
import 'taskbar_artwork.dart';

/// Windows thumbnail controls share the active session even when the window
/// is minimized. The host releases them before destroying the native window.
final class DesktopTaskbar with WidgetsBindingObserver {
  DesktopTaskbar(
    this._window,
    this._session,
    this._listening,
    this._library,
    this._locale,
  ) {
    if (!Platform.isWindows) return;
    try {
      if (!native.WindowTaskbar.isSupported()) return;
      final bar = _window.taskbar;
      if (bar == null) return;
      _bar = bar;
      // The HWND may have survived a Dart hot restart.
      bar.clearThumbnailButtons();
      bar.resetThumbnail();
      _listener = bar.addListener(handleEvent);
      WidgetsBinding.instance.addObserver(this);
      _changes.addListener(_refresh);
      unawaited(_loadIcons());
    } catch (error) {
      debugPrint('Taskbar unavailable: $error');
      dispose();
    }
  }

  final native.Window _window;
  final PlaybackSession _session;
  final ListeningController _listening;
  final LibraryController _library;
  final ValueListenable<Locale> _locale;
  late final _changes = Listenable.merge([
    _session,
    _session.playback.controls,
    _listening,
    _library,
    _locale,
  ]);
  native.WindowTaskbar? _bar;
  native.ListenerId? _listener;
  final _buttons = <_Button>[];
  Map<TaskbarIcon, native.Image> _icons = {};
  int _iconGeneration = 0;
  PlaybackTrack? _track;
  PlaybackTrack? _saving;
  PlaybackTrack? _failed;
  String _title = 'Shizuku';
  TaskbarCover? _cover;
  bool _loadingCover = false;

  @override
  void didChangePlatformBrightness() => unawaited(_loadIcons());

  Future<void> _loadIcons() async {
    final generation = ++_iconGeneration;
    final brightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final icons = <TaskbarIcon, native.Image>{};
    try {
      for (final symbol in TaskbarIcon.values) {
        icons[symbol] = await symbol.render(brightness);
        if (_bar == null || generation != _iconGeneration) return;
      }
      final previous = _icons;
      _icons = icons;
      for (final image in previous.values) {
        image.dispose();
      }
      _refresh();
    } catch (error) {
      debugPrint('Taskbar icons unavailable: $error');
    } finally {
      if (!identical(icons, _icons)) {
        for (final image in icons.values) {
          image.dispose();
        }
      }
    }
  }

  void _refresh() {
    final bar = _bar;
    if (bar == null || _icons.isEmpty || _session.isRetiring) return;
    final state = _session.playback.snapshot;
    final song = state.track;
    final changed = !identical(song, _track);
    if (changed) _failed = null;
    _track = song;
    final details = _listening.details;
    final title = song == null
        ? 'Shizuku'
        : '${details.title ?? song.title} — Shizuku';
    if (title != _title) {
      _title = title;
      _window.title = title;
    }
    if (song == null) {
      if (changed) {
        _cover = null;
        bar.resetThumbnail();
        for (final button in _buttons) {
          button.control.isVisible = false;
        }
      }
      return;
    }

    final strings = lookupAppLocalizations(_locale.value);
    final favorite = _library.favoriteForSong(
      song.id,
      song.path,
      song.identity,
    );
    final retry = state.failure != null;
    final playing = state.playWhenReady;
    final controls = [
      (
        TaskbarIcon.previous,
        strings.previousTrack,
        _session.canPrevious,
        _session.previous,
      ),
      (
        retry
            ? TaskbarIcon.retry
            : playing
            ? TaskbarIcon.pause
            : TaskbarIcon.play,
        retry
            ? strings.retry
            : playing
            ? strings.pause
            : strings.play,
        !_session.snapshot.loading && (state.canControl || retry),
        _session.toggleOrRetry,
      ),
      (TaskbarIcon.next, strings.nextTrack, _session.canNext, _session.next),
      (
        favorite.liked ? TaskbarIcon.liked : TaskbarIcon.like,
        identical(_failed, song)
            ? strings.retry
            : favorite.liked
            ? strings.unlikeSong
            : strings.likeSong,
        _saving == null && favorite.change != null,
        _toggleFavorite,
      ),
    ];
    for (final (index, spec) in controls.indexed) {
      final (symbol, text, enabled, action) = spec;
      final image = _icons[symbol]!;
      if (_buttons.length == index) {
        final control = native.TaskbarThumbnailButton.create(image, text);
        if (control == null) return;
        control.isEnabled = enabled;
        _buttons.add(_Button(control, action, image));
        bar.addThumbnailButton(control);
      } else {
        _buttons[index].update(image, text, enabled);
      }
    }

    final source = (path: song.artworkPath, embedded: details.artwork);
    if (source == _cover) return;
    _cover = source;
    if (source.path == null && source.embedded == null) {
      bar.setThumbnail(_icons[TaskbarIcon.missing]!);
    } else if (!_loadingCover) {
      unawaited(_loadCover());
    }
  }

  Future<void> _loadCover() async {
    _loadingCover = true;
    try {
      // Decode at most one cover at a time. Skip superseded songs.
      while (_cover != null) {
        final source = _cover!;
        if (source.path == null && source.embedded == null) return;
        native.Image? image;
        try {
          final data = await taskbarCover(source);
          if (source != _cover) continue;
          if (data != null) image = native.Image.fromBase64(data);
        } catch (error) {
          if (source != _cover) continue;
          debugPrint('Taskbar artwork unavailable: $error');
        }
        try {
          _bar?.setThumbnail(image ?? _icons[TaskbarIcon.missing]!);
        } finally {
          image?.dispose();
        }
        break;
      }
    } finally {
      _loadingCover = false;
    }
  }

  Future<void> handleEvent(native.TaskbarEvent event) async {
    if (event is! native.TaskbarThumbnailButtonClickedEvent ||
        _bar == null ||
        _session.isRetiring ||
        _track == null ||
        !identical(_session.playback.snapshot.track, _track)) {
      return;
    }
    for (final button in _buttons) {
      if (button.control.id == event.buttonId && button.control.isEnabled) {
        return button.action();
      }
    }
  }

  Future<void> _toggleFavorite() async {
    final song = _track;
    if (song == null) return;
    final change = _library
        .favoriteForSong(song.id, song.path, song.identity)
        .change;
    if (change == null || _saving != null) return;
    _saving = song;
    _failed = null;
    _refresh();
    try {
      await _library.collections.changeCollection(change);
    } catch (error) {
      if (identical(song, _track)) _failed = song;
      debugPrint('Taskbar favorite unavailable: $error');
    } finally {
      _saving = null;
      _refresh();
    }
  }

  void dispose() {
    final bar = _bar;
    if (bar == null) return;
    _bar = null;
    _cover = null;
    _changes.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    if (_listener case final listener?) bar.removeListener(listener);
    bar.clearThumbnailButtons();
    bar.resetThumbnail();
    for (final button in _buttons) {
      button.control.dispose();
    }
    _buttons.clear();
    for (final icon in _icons.values) {
      icon.dispose();
    }
    _icons.clear();
    bar.dispose();
  }
}

final class _Button {
  _Button(this.control, this.action, this.image);

  final native.TaskbarThumbnailButton control;
  final Future<void> Function() action;
  native.Image image;

  void update(native.Image icon, String text, bool enabled) {
    if (!identical(icon, image)) {
      image = icon;
      control.icon = icon;
    }
    if (control.tooltip != text) control.tooltip = text;
    if (control.isEnabled != enabled) control.isEnabled = enabled;
    if (!control.isVisible) control.isVisible = true;
  }
}
