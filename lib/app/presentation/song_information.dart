import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../features/library/application/song_file_reader.dart';
import '../../features/library/domain/library_snapshot.dart';
import '../../features/playback/domain/playback_state.dart';
import '../../features/playback/presentation/playback_progress.dart'
    show playbackTime;
import '../../features/playback/presentation/track_artwork.dart';
import '../../l10n/app_localizations.dart';
import '../library_playback.dart';

class SongInformation extends InheritedWidget {
  const SongInformation({
    required this.readFile,
    required this.trackById,
    required super.child,
    super.key,
  });

  final ReadSongFile readFile;
  final TrackSummary? Function(int) trackById;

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
    final track = song.id == null ? null : scope.trackById(song.id!);
    final path = track?.path ?? song.path;
    final file = track?.missing == true ? null : scope.readFile(path);
    return showDialog<void>(
      context: context,
      builder: (context) => _SongDialog(song: song, track: track, file: file),
    );
  }

  @override
  bool updateShouldNotify(SongInformation oldWidget) =>
      readFile != oldWidget.readFile || trackById != oldWidget.trackById;
}

class _SongDialog extends StatelessWidget {
  const _SongDialog({
    required this.song,
    required this.track,
    required this.file,
  });

  final PlaybackTrack song;
  final TrackSummary? track;
  final Future<SongFileDetails?>? file;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return AlertDialog(
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: (MediaQuery.sizeOf(context).height * .7).clamp(0.0, 560.0),
      ),
      title: Text(strings.songInformation),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 488,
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
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }

  Widget _content(
    BuildContext context,
    SongFileDetails? details,
    bool loading,
  ) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final path = track?.path ?? song.path;
    final tags = details?.tags;
    final artist =
        tags?.artist ?? track?.artist ?? song.artist ?? s.unknownArtist;
    final title = tags == null || tags.title == p.windows.basename(path)
        ? track?.title ?? song.title
        : tags.title;
    final duration =
        track?.durationMs ??
        song.measuredDuration?.inMilliseconds ??
        details?.durationMs;
    final type = p.windows.extension(path);
    final rate = details?.bitrate;
    final average =
        rate == null &&
            details?.codec != null &&
            duration != null &&
            duration > 0
        ? (details!.size * 8 / duration).round()
        : null;
    final metadata = <String, Object?>{
      s.orderAlbum: tags?.album ?? track?.album ?? song.album,
      s.albumArtist: tags?.albumArtist ?? track?.albumArtist,
    };
    final numbers = <String, Object?>{
      s.songGenre: tags?.genre ?? track?.genre,
      s.releaseYear: tags?.year,
      s.discNumber: tags?.discNumber ?? track?.discNumber,
      s.trackNumber: tags?.trackNumber ?? track?.trackNumber,
    };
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
        Row(
          children: [
            TrackArtwork(
              path: track?.artworkPath ?? song.artworkPath,
              bytes: tags?.artworkData,
              size: 72,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    artist,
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
