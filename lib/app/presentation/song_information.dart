import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../features/library/application/library_controller.dart';
import '../../features/library/application/song_file_reader.dart';
import '../../features/library/domain/library_snapshot.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../features/playback/presentation/playback_progress.dart'
    show playbackTime;
import '../../features/playback/presentation/track_artwork.dart';
import '../../features/tags/application/tag_edit_controller.dart';
import '../../features/tags/domain/song_tags.dart';
import '../../features/tags/presentation/tag_editor_panel.dart';
import '../../features/tags/presentation/tag_labels.dart';
import '../../l10n/app_localizations.dart';
import '../library_playback.dart';
import '../song_details.dart';
import 'app_notifications.dart';
import 'dialog_section.dart';

class SongInformation extends InheritedWidget {
  const SongInformation({
    required this.readFile,
    required this.library,
    required this.onEdited,
    required super.child,
    super.key,
  });

  final ReadSongFile readFile;
  final LibraryController? library;
  final TagsChanged onEdited;

  static MenuItemButton libraryItem(BuildContext context, TrackSummary track) =>
      item(context, libraryPlaybackTrack(track));

  static MenuItemButton item(BuildContext context, PlaybackTrack song) =>
      MenuItemButton(
        leadingIcon: const Icon(Symbols.info_rounded),
        onPressed: () => _show(context, song),
        child: Text(AppLocalizations.of(context).songInformation),
      );

  static Future<void> showMissing(BuildContext context, TrackSummary track) =>
      _show(context, libraryPlaybackTrack(track));

  static Future<void> _show(BuildContext context, PlaybackTrack song) {
    final scope = context.getInheritedWidgetOfExactType<SongInformation>()!;
    return showDialog<void>(
      context: context,
      builder: (_) => _SongDialog(scope: scope, song: song),
    );
  }

  static Future<void> editSelected(
    BuildContext context,
    List<TrackSummary> tracks, {
    required bool playlistOrder,
  }) async {
    final scope = context.getInheritedWidgetOfExactType<SongInformation>()!;
    final library = scope.library;
    final store = library?.tagStore;
    if (library == null || store == null || tracks.length < 2) return;
    final notices = AppNotifications.of(context);
    final s = AppLocalizations.of(context);
    final saved = await showDialog<int>(
      context: context,
      builder: (context) => _SongSurface(
        editing: true,
        child: TagEditorPanel(
          library: library,
          store: store,
          tracks: tracks,
          playlistOrder: playlistOrder,
          onChanged: scope.onEdited,
          onClose: (count) => Navigator.pop(context, count),
        ),
      ),
    );
    if (saved != null && saved > 0 && notices.mounted) {
      notices.show(SnackBar(content: Text(s.tagSaved(saved))));
    }
  }

  @override
  bool updateShouldNotify(SongInformation oldWidget) =>
      readFile != oldWidget.readFile ||
      library != oldWidget.library ||
      onEdited != oldWidget.onEdited;
}

class _SongSurface extends StatelessWidget {
  const _SongSurface({required this.editing, required this.child});
  final bool editing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    constraints: const BoxConstraints(maxWidth: 648),
    clipBehavior: Clip.antiAlias,
    child: DialogSection(section: editing, child: child),
  );
}

class _SongDialog extends StatefulWidget {
  const _SongDialog({required this.song, required this.scope});

  final PlaybackTrack song;
  final SongInformation scope;

  @override
  State<_SongDialog> createState() => _SongDialogState();
}

class _SongDialogState extends State<_SongDialog> {
  late PlaybackTrack song;
  TrackSummary? track;
  Future<SongFileDetails?>? file;
  TagDocument? _editable;
  TagFailure? _reason;
  bool _editing = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final scope = widget.scope;
    final library = scope.library;
    final original = widget.song;
    final entry = original.id == null
        ? library?.trackByPath(original.path)
        : library?.trackById(original.id!);
    track = entry;
    song = entry == null ? original : libraryPlaybackTrack(entry);
    file = entry?.missing == true ? null : scope.readFile(song.path);
    _editable = null;
    _reason = null;
    _editing = false;
    final revision = ++_revision;
    if (entry != null && entry.playable && library?.tagStore != null) {
      _checkWritable(entry, revision);
    }
  }

  Future<void> _checkWritable(TrackSummary entry, int revision) async {
    try {
      await file;
      if (!mounted || _revision != revision) return;
      final store = widget.scope.library?.tagStore;
      if (store == null) return;
      final doc = await TagEditController.read(store, entry, batch: false);
      if (mounted && revision == _revision) setState(() => _editable = doc);
    } catch (error) {
      if (mounted && revision == _revision) {
        setState(
          () => _reason = error is TagFailure ? error : TagFailure.unavailable,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      _SongSurface(editing: _editing, child: _panel(context));

  Widget _panel(BuildContext context) {
    final library = widget.scope.library;
    final store = library?.tagStore;
    final entry = track;
    final strings = AppLocalizations.of(context);
    if (_editing && library != null && store != null && entry != null) {
      return TagEditorPanel(
        library: library,
        store: store,
        tracks: [entry],
        initial: _editable,
        onChanged: widget.scope.onEdited,
        onClose: (_) => setState(_load),
        fileInformation: FutureBuilder<SongFileDetails?>(
          future: file,
          builder: (context, state) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SelectionArea(
              child: _fileInfo(
                context,
                state.data,
                state.connectionState == ConnectionState.waiting,
              ),
            ),
          ),
        ),
      );
    }
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 488,
        maxHeight: (MediaQuery.sizeOf(context).height * .7).clamp(0.0, 560.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    namesRoute: true,
                    header: true,
                    child: Text(
                      strings.songInformation,
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                ),
                if (entry?.playable == true && store != null)
                  Tooltip(
                    message: _reason == null
                        ? strings.editTags
                        : tagError(strings, _reason!),
                    child: IconButton(
                      key: const ValueKey('song-edit'),
                      onPressed: _editable == null
                          ? null
                          : () => setState(() => _editing = true),
                      icon: const Icon(Symbols.edit_rounded),
                    ),
                  ),
              ],
            ),
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: DefaultTextStyle(
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: FutureBuilder<SongFileDetails?>(
                  future: file,
                  builder: (context, snapshot) => SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SelectionArea(
                      child: _content(
                        context,
                        snapshot.data,
                        snapshot.connectionState == ConnectionState.waiting,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context,
    SongFileDetails? details,
    bool loading,
  ) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final info = SongDetails(song, track, details);
    final metadata = <String, Object?>{
      s.orderAlbum: info.album,
      s.albumArtist: info.albumArtist,
    };
    final numbers = <String, Object?>{
      s.songGenre: info.genre,
      s.releaseYear: details?.tags?.year,
      s.discNumber: info.discNumber,
      s.trackNumber: info.trackNumber,
      if (track != null)
        s.listenCount:
            widget.scope.library?.snapshot.history[track!.id]?.plays ?? 0,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TrackArtwork(
              path: info.artworkPath,
              bytes: details?.tags?.artworkData,
              size: 72,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    info.artist ?? s.unknownArtist,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _fields(context, metadata),
        _fields(context, numbers, pair: true),
        const Divider(height: 24),
        _fileInfo(context, details, loading),
      ],
    );
  }

  Widget _fileInfo(
    BuildContext context,
    SongFileDetails? details,
    bool loading,
  ) {
    final s = AppLocalizations.of(context);
    final info = SongDetails(song, track, details);
    final path = info.path;
    final duration = info.durationMs;
    final type = p.windows.extension(path);
    final rate = details?.bitrate;
    final average = info.averageBitrateKbps;
    final technical = <String, Object?>{
      if (type.length > 1) s.fileFormat: type.substring(1).toUpperCase(),
      s.audioCodec: details?.codec?.toUpperCase(),
      if (duration != null && duration > 0)
        s.orderDuration: playbackTime(Duration(milliseconds: duration)),
      if (details != null) s.fileSize: _size(details.size),
      if (details?.sampleRate case final value?) s.sampleRate: '$value Hz',
      if (rate != null) s.audioBitrate: '${(rate / 1000).round()} kbps',
      if (average != null && average > 0) s.averageBitrate: '$average kbps',
      if (details?.bitDepth case final value?) s.bitDepth: '$value bit',
      s.audioChannels: details?.channels,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loading)
          const LinearProgressIndicator()
        else if (details == null)
          Text(s.songFileUnavailable),
        _fields(context, technical, pair: true),
        const Divider(height: 24),
        _fields(context, {
          s.fileName: p.windows.basename(path),
          s.filePath: path,
        }),
      ],
    );
  }

  Widget _fields(
    BuildContext context,
    Map<String, Object?> values, {
    bool pair = false,
  }) {
    final body = Theme.of(context).textTheme.bodyMedium;
    final label = body?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final fields = values.entries.where((e) => e.value != null).toList();
    final scale = MediaQuery.textScalerOf(context);
    final columns =
        pair && scale.scale(14) <= 17 && MediaQuery.sizeOf(context).width >= 568
        ? 2
        : 1;

    Widget cell(MapEntry<String, Object?> field) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: scale.scale(86).clamp(86.0, 146.0),
          child: Text(field.key, style: label),
        ),
        Expanded(child: Text(field.value.toString(), style: body)),
      ],
    );

    return Column(
      children: [
        for (var i = 0; i < fields.length; i += columns)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cell(fields[i])),
                if (columns == 2 && i + 1 < fields.length) ...[
                  const SizedBox(width: 16),
                  Expanded(child: cell(fields[i + 1])),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KiB', 'MiB', 'GiB', 'TiB'];
    var value = bytes / 1024;
    var index = 0;
    while (value >= 1024 && index < units.length - 1) {
      value /= 1024;
      index++;
    }
    return '${value.toStringAsFixed(2)} ${units[index]}';
  }
}
