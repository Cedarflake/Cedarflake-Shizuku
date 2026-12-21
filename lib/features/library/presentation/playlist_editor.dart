import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/dialog_section.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';
import '../domain/personal_library.dart';
import 'collection_artwork.dart';

Future<int?> editPlaylist(
  BuildContext context,
  LibraryController library, {
  Playlist? playlist,
  List<TrackSummary> initial = const [],
  List<PlaylistSong>? queue,
}) => showDialog<int>(
  context: context,
  builder: (context) => _PlaylistEditor(
    library: library,
    playlist: playlist,
    initial: initial,
    queue: queue,
  ),
);

class _PlaylistEditor extends StatefulWidget {
  const _PlaylistEditor({
    required this.library,
    required this.playlist,
    required this.initial,
    required this.queue,
  }) : assert(playlist == null || queue == null);
  final LibraryController library;
  final Playlist? playlist;
  final List<TrackSummary> initial;
  final List<PlaylistSong>? queue;
  @override
  State<_PlaylistEditor> createState() => _PlaylistEditorState();
}

enum _PlaylistError { cover, changed, save }

class _PlaylistEditorState extends State<_PlaylistEditor> {
  late final _name = TextEditingController(text: widget.playlist?.name);
  late final _description = TextEditingController(
    text: widget.playlist?.description,
  );
  late final _songs = widget.playlist == null
      ? widget.initial
      : widget.library.lists.ordered(widget.playlist!.trackIds);
  bool _pick = false;
  bool _busy = false;
  bool _reset = false;
  _PlaylistError? _error;
  Uint8List? _cover;

  bool get _canSave =>
      !_busy &&
      _name.text.trim().isNotEmpty &&
      (_name.text.trim() != widget.playlist?.name ||
          _description.text.trim() != widget.playlist?.description ||
          _cover != null ||
          _reset);

  void _selected(Uint8List bytes) => setState(() {
    _cover = bytes;
    _reset = false;
    _pick = false;
    _error = null;
  });

  Future<void> _local() async {
    try {
      final bytes = await widget.library.files?.chooseCover();
      if (mounted && bytes != null) _selected(bytes);
    } catch (_) {
      if (mounted) setState(() => _error = _PlaylistError.cover);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final draft = PlaylistDraft(
        name: _name.text,
        description: _description.text,
        cover: _cover,
        resetCover: _reset,
      );
      final queue = widget.queue;
      final id = await widget.library.collections.changeCollection(
        queue == null
            ? SavePlaylist(
                draft,
                original: widget.playlist,
                initial: [for (final song in widget.initial) song.id],
              )
            : SaveQueueToPlaylist.create(queue, draft),
      );
      if (mounted) Navigator.of(context).pop(id);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error == LibraryFailure.changed
              ? _PlaylistError.changed
              : _PlaylistError.save;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final error = switch (_error) {
      _PlaylistError.cover => s.coverLoadError,
      _PlaylistError.changed => s.listChanged,
      _PlaylistError.save => s.playlistError,
      null => null,
    };
    final title = widget.playlist == null ? s.newPlaylist : s.editPlaylist;
    final custom =
        _cover != null || (!_reset && widget.playlist?.customCover == true);
    final canPick = widget.library.files != null;
    final compact =
        MediaQuery.sizeOf(context).width < 600 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    const spacing = SizedBox(height: 18);
    final choose = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          onPressed: !canPick || _busy
              ? null
              : () => setState(() => _pick = true),
          child: Text(s.coverPick, textAlign: TextAlign.center),
        ),
        if (custom)
          IconButton(
            tooltip: s.coverReset,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _reset = widget.playlist?.customCover == true;
                    _cover = null;
                  }),
            icon: const Icon(Symbols.undo_rounded),
          ),
      ],
    );
    final picture = Tooltip(
      message: s.coverChoose,
      child: InkWell(
        key: const ValueKey('playlist-cover'),
        borderRadius: BorderRadius.circular(16),
        onTap: !canPick || _busy ? null : _local,
        child: SizedBox.square(
          dimension: compact ? 112 : 150,
          child: PlaylistArtwork(
            library: widget.library,
            playlist: widget.playlist,
            tracks: _songs,
            replacement: _cover,
            reset: _reset,
            radius: 16,
          ),
        ),
      ),
    );
    final fields = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('playlist-name'),
          controller: _name,
          autofocus: true,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: s.playlistName,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        spacing,
        TextField(
          key: const ValueKey('playlist-description'),
          controller: _description,
          enabled: !_busy,
          minLines: 2,
          maxLines: 3,
          decoration: InputDecoration(
            alignLabelWithHint: true,
            labelText: s.playlistDescription,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      children: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(s.libraryCancel),
        ),
        FilledButton(
          key: const ValueKey('save-playlist'),
          onPressed: _canSave ? _save : null,
          child: Text(
            widget.playlist == null ? s.playlistCreate : s.saveChanges,
          ),
        ),
      ],
    );
    return PopScope<int>(
      canPop: !_pick && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _pick) setState(() => _pick = false);
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 544),
        clipBehavior: Clip.antiAlias,
        child: DialogSection(
          section: _pick,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _pick
                ? AlbumPicker(
                    library: widget.library,
                    tracks: _songs,
                    onSelect: _selected,
                    onBack: () => setState(() => _pick = false),
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 24),
                        if (compact) ...[
                          Center(child: picture),
                          Center(child: choose),
                          spacing,
                          fields,
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              picture,
                              const SizedBox(width: 22),
                              Expanded(child: fields),
                            ],
                          ),
                        if (error != null)
                          Text(
                            error,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (!compact)
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 150,
                                  ),
                                  child: Center(widthFactor: 1, child: choose),
                                ),
                              ),
                            Expanded(child: buttons),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }
}
