import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/dialog_section.dart';
import '../../../app/presentation/shizuku_loading.dart';
import '../../../l10n/app_localizations.dart';
import '../../library/application/library_controller.dart';
import '../../library/domain/library_snapshot.dart';
import '../../library/presentation/collection_artwork.dart';
import '../application/tag_edit_controller.dart';
import '../application/tag_store.dart';
import '../domain/song_tags.dart';
import 'tag_basics.dart';
import 'tag_cover.dart';
import 'tag_footer.dart';
import 'tag_preview.dart';

class TagEditorPanel extends StatefulWidget {
  const TagEditorPanel({
    required this.library,
    required this.store,
    required this.tracks,
    required this.onChanged,
    required this.onClose,
    this.initial,
    this.fileInformation,
    this.playlistOrder = false,
    super.key,
  });
  final LibraryController library;
  final TagStore store;
  final List<TrackSummary> tracks;
  final TagsChanged onChanged;
  final ValueChanged<int> onClose;
  final TagDocument? initial;
  final Widget? fileInformation;
  final bool playlistOrder;

  @override
  State<TagEditorPanel> createState() => _TagEditorPanelState();
}

class _TagEditorPanelState extends State<TagEditorPanel>
    with SingleTickerProviderStateMixin {
  late final _editor = TagEditController(
    widget.store,
    widget.tracks,
    widget.onChanged,
  );
  late final _tabs = TabController(length: 3, vsync: this);
  TagInputs? _controls;
  bool _picker = false;
  bool _selecting = false;
  int? _detail;
  String? _message;
  bool _error = false;
  bool get _batch => _editor.tracks.length > 1;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_tabChanged);
    unawaited(_editor.open(initial: widget.initial));
  }

  void _tabChanged() {
    if (_tabs.index != 2 && _detail != null) setState(() => _detail = null);
  }

  void _changed() => setState(() {
    _message = null;
    _error = false;
  });

  void _back() {
    if (_editor.saving || _selecting) return;
    if (_picker) {
      setState(() => _picker = false);
    } else if (_detail != null) {
      setState(() => _detail = null);
    } else {
      widget.onClose(_editor.saved);
    }
  }

  Future<void> _save() async {
    if (!_editor.canSave || _selecting) return;
    setState(() {
      _detail = null;
      _message = null;
    });
    final complete = await _editor.save();
    if (!mounted) return;
    if (complete) {
      widget.onClose(_editor.saved);
    } else if (_batch) {
      _tabs.animateTo(2);
    }
  }

  Future<void> _file(Future<String?> Function() work, String failure) async {
    if (_selecting || _editor.busy) return;
    setState(() {
      _selecting = true;
      _message = null;
      _error = false;
    });
    try {
      _message = await work();
    } catch (_) {
      _error = true;
      _message = failure;
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  Future<void> _pickCover() async {
    final data = await widget.library.files?.chooseCover();
    if (data != null && mounted) await _editor.setArtwork(data);
  }

  Future<void> _chooseAlbum(Uint8List image) async {
    setState(() => _picker = false);
    await _file(() async {
      await _editor.setArtwork(image);
      return null;
    }, AppLocalizations.of(context).coverLoadError);
  }

  void _lyrics(String text) {
    _editor.draft!.setText(TagField.lyrics, text);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final s = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) {
        final draft = _editor.draft;
        if (draft != null) _controls ??= TagInputs(draft);
        final busy = _selecting || _editor.busy;
        return PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _back();
          },
          child: DialogSection(
            section: _picker,
            child: _picker
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: AlbumPicker(
                      library: widget.library,
                      onBack: _back,
                      onSelect: _chooseAlbum,
                    ),
                  )
                : SizedBox(
                    width: 648,
                    height: scale.scale(474).clamp(474.0, 640.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _batch ? s.editBatch : s.editTags,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall,
                                ),
                              ),
                              if (_batch) ...[
                                const SizedBox(width: 10),
                                Text(
                                  s.trackCount(_editor.tracks.length),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        TabBar(
                          controller: _tabs,
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          padding: const EdgeInsetsDirectional.only(start: 10),
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          splashBorderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                          tabs: [
                            Tab(text: s.tagBasics),
                            Tab(text: _batch ? s.tagNumbering : s.tagLyrics),
                            Tab(text: _batch ? s.tagPreview : s.tagFile),
                          ],
                        ),
                        Expanded(
                          child: draft == null
                              ? _editor.total > 1
                                    ? const SizedBox.shrink()
                                    : const ShizukuLoading()
                              : IgnorePointer(
                                  ignoring: busy,
                                  child: ExcludeFocus(
                                    excluding: busy,
                                    child: _pages(s),
                                  ),
                                ),
                        ),
                        TagFooter(
                          editor: _editor,
                          message: _message,
                          error: _error,
                          selecting: _selecting,
                          onSave: _save,
                          onClose: () => widget.onClose(_editor.saved),
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _pages(AppLocalizations s) {
    final draft = _editor.draft!;
    final inputs = _controls!;
    final files = widget.library.files;
    final detail = _detail;
    return TabBarView(
      controller: _tabs,
      children: [
        TagBasics(
          draft: draft,
          controls: inputs,
          onChanged: _changed,
          cover: TagCover(
            library: widget.library,
            editor: _editor,
            onChanged: _changed,
            onPick: () => setState(() => _picker = true),
            onChoose: () => _file(() async {
              await _pickCover();
              return null;
            }, s.coverLoadError),
            onExport: (bytes) => _file(() async {
              final saved = await files!.saveCover(
                widget.tracks.single.title,
                bytes,
              );
              return saved ? s.coverSaved : null;
            }, s.coverSaveError),
          ),
        ),
        if (_batch) ...[
          TagNumbering(
            editor: _editor,
            start: inputs.first,
            onChanged: _changed,
            playlistOrder: widget.playlistOrder,
          ),
          DialogSection(
            section: detail,
            child: detail == null
                ? TagPreview(
                    editor: _editor,
                    open: (i) => setState(() => _detail = i),
                  )
                : TagDifferences(editor: _editor, index: detail, onBack: _back),
          ),
        ] else ...[
          TagLyrics(
            lyrics: inputs[TagField.lyrics],
            onChanged: _lyrics,
            onImport: files == null
                ? null
                : () => _file(() async {
                    final text = await files.chooseLyrics();
                    if (text != null && mounted) {
                      inputs[TagField.lyrics].text = text;
                      _lyrics(text);
                    }
                    return null;
                  }, s.tagLyricsError),
          ),
          widget.fileInformation ?? const SizedBox.shrink(),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    _controls?.dispose();
    _editor.dispose();
    super.dispose();
  }
}
