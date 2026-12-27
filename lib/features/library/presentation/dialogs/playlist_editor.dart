import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/dialog_section.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/collections/library_collections.dart';
import '../../application/library_controller.dart';
import '../../application/library_failure.dart';
import '../../domain/personal_library.dart';
import '../../domain/personal_lists.dart';
import '../widgets/playlist_cassette.dart';
import 'album_picker.dart';

Future<int?> editPlaylist(
  BuildContext context,
  LibraryController library, {
  Playlist? playlist,
  PlaylistSelection initial = const PlaylistSelection.tracks([]),
}) => showDialog<int>(
  context: context,
  builder: (context) =>
      _PlaylistEditor(library: library, playlist: playlist, initial: initial),
);

class _PlaylistEditor extends StatefulWidget {
  const _PlaylistEditor({
    required this.library,
    required this.playlist,
    required this.initial,
  });
  final LibraryController library;
  final Playlist? playlist;
  final PlaylistSelection initial;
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
      ? widget.initial.tracks
      : widget.library.lists.ordered(widget.playlist!.trackIds);
  late final _art = PersonalLists.covers(_songs, limit: 4);
  late final _duration = playlistDuration(_songs);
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
      final bytes = await widget.library.media?.chooseCover();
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
      final id = await widget.library.collections.savePlaylist(
        draft,
        original: widget.playlist,
        initial: widget.initial,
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
    final canPick = widget.library.media != null;
    final compact =
        MediaQuery.sizeOf(context).width < 544 ||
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
    final picture = SizedBox(
      width: compact ? 164 : 192,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          PlaylistCassette(
            key: const ValueKey('playlist-cover'),
            preview: true,
            library: widget.library,
            playlist: widget.playlist,
            tracks: _art,
            duration: _duration,
            tooltip: s.coverChoose,
            onPressed: !canPick || _busy ? null : _local,
            replacement: _cover,
            reset: _reset,
          ),
          choose,
        ],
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
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 24),
                        if (compact) ...[
                          Center(child: picture),
                          spacing,
                          fields,
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              picture,
                              const SizedBox(width: 20),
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
                        buttons,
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
