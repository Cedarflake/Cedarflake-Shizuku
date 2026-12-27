import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/panel_header.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_snapshot.dart';
import 'song_actions.dart';

typedef SelectionBuilder = Widget Function(
  SongSelectionState selection,
  Widget? toolbar,
);

/// Selection belongs to the visible order, not to mounted sliver children.
class SongSelection extends StatefulWidget {
  const SongSelection({
    required List<TrackSummary> tracks,
    required this.builder,
    this.loading = false,
    this.remove,
    this.inlineToolbar = false,
    this.scope,
    super.key,
  }) : tracks = loading ? const [] : tracks;

  // Pending rows are paint only. Never expose them to selection actions.
  final bool loading;
  final List<TrackSummary> tracks;
  final SelectionBuilder builder;
  final bool inlineToolbar;
  // Reset the selection without replacing the header and its tab controller.
  final Object? scope;
  final ValueChanged<List<TrackSummary>>? remove;

  @override
  State<SongSelection> createState() => SongSelectionState();
}

class SongSelectionState extends State<SongSelection> {
  final _focus = FocusNode();
  final _ids = <int>{};
  int? _anchor;
  bool get active => !widget.loading && _ids.isNotEmpty;
  int get count => _ids.length;
  ValueChanged<List<TrackSummary>>? get remove => widget.remove;
  bool contains(int id) => _ids.contains(id);
  bool includesRow(int index) =>
      index >= 0 &&
      index < widget.tracks.length &&
      contains(widget.tracks[index].id);
  List<TrackSummary>? _ordered;
  List<TrackSummary> get selected => _ordered ??= [
    for (final song in widget.tracks)
      if (_ids.contains(song.id)) song,
  ];

  @override
  void didUpdateWidget(SongSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading && widget.scope == oldWidget.scope) {
      // Reconcile IDs and the range anchor once the new order arrives.
      _ordered = null;
      return;
    }
    if (widget.scope != oldWidget.scope || widget.tracks.isEmpty) {
      _ids.clear();
      _ordered = null;
      _anchor = null;
      return;
    }
    if (oldWidget.tracks != widget.tracks && (active || _anchor != null)) {
      _ordered = null;
      final remaining = widget.tracks.map((t) => t.id).toSet();
      _ids.retainAll(remaining);
      if (!remaining.contains(_anchor)) _anchor = null;
    }
  }

  void restoreFocus() {
    if (mounted && active && ModalRoute.of(context)?.isCurrent != false) {
      _focus.requestFocus();
    }
  }

  void clear() {
    _ordered = null;
    if (active) setState(_ids.clear);
    _focus.requestFocus();
  }

  void _all() {
    if (widget.tracks.isEmpty) return;
    _focus.requestFocus();
    _ordered = null;
    setState(() => _ids.addAll(widget.tracks.map((t) => t.id)));
  }

  void choose(int index, {VoidCallback? play, bool artwork = false}) {
    if (widget.loading) return;
    final keys = HardwareKeyboard.instance;
    final ctrl = keys.isControlPressed || keys.isMetaPressed;
    final shift = keys.isShiftPressed;
    final tracks = widget.tracks;
    final id = tracks[index].id;
    _focus.requestFocus();
    if (!active && !ctrl && !shift && !artwork) {
      _anchor = id;
      play?.call();
      return;
    }
    setState(() {
      _ordered = null;
      final anchor = shift ? tracks.indexWhere((t) => t.id == _anchor) : -1;
      if (anchor >= 0) {
        if (!ctrl) _ids.clear();
        for (
          var i = anchor < index ? anchor : index;
          i <= (anchor > index ? anchor : index);
          i++
        ) {
          _ids.add(tracks[i].id);
        }
      } else {
        _anchor = id;
        if (!_ids.add(id)) _ids.remove(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        if (widget.tracks.isNotEmpty)
          const SingleActivator(LogicalKeyboardKey.keyA, control: true): _all,
        if (active) const SingleActivator(LogicalKeyboardKey.escape): clear,
      },
      child: Focus(
        focusNode: _focus,
        skipTraversal: true,
        // A background refresh can populate an empty nested route while
        // the search field or its menu owns focus outside that navigator.
        autofocus:
            widget.tracks.isNotEmpty &&
            (_focus.context == null ||
                Navigator.of(context).focusNode.hasFocus),
        child: widget.builder(this, active ? _toolbar(context) : null),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final actions = SongActions.of(context);
    final songs = selected;
    final complete = songs.length == widget.tracks.length;
    final liked = actions.library.collections.saved(songs);
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    void all() => complete ? clear() : _all();
    final controls = Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, end: 12),
      child: LayoutBuilder(
        builder: (context, bounds) => Row(
          children: [
            IconButton(
              onPressed: clear,
              tooltip: s.closeSelection,
              icon: const Icon(Symbols.close_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.songsSelected(songs.length),
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Tooltip(
              message: s.selectAllSongs,
              child: Checkbox(
                semanticLabel: s.selectAllSongs,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                tristate: true,
                value: complete ? true : null,
                onChanged: (_) => all(),
              ),
            ),
            if (bounds.maxWidth > MediaQuery.textScalerOf(context).scale(430))
              InkWell(
                onTap: all,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12, bottom: 2),
                  child: Text(s.selectAllSongs),
                ),
              ),
            IconButton(
              onPressed: () => actions.favorite(context, songs),
              tooltip: liked ? s.unlikeSong : s.likeSong,
              icon: Icon(Symbols.favorite_rounded, fill: liked ? 1 : 0),
            ),
            if (actions.enqueue != null) AddToQueueButton(tracks: songs),
            if (actions.addToPlaylist != null)
              IconButton(
                onPressed: () => actions.addToPlaylist!(context, songs)
                    .whenComplete(restoreFocus),
                tooltip: s.addToPlaylist,
                icon: const Icon(Symbols.playlist_add_rounded),
              ),
            ActionMenuButton(
              tooltip: s.trackActions,
              children: actions.menu(
                context,
                songs,
                remove: widget.remove,
                onReturn: restoreFocus,
              ),
            ),
          ],
        ),
      ),
    );
    if (widget.inlineToolbar) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(16),
          child: Center(child: controls),
        ),
      );
    }
    return Material(
      color: colors.secondaryContainer,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: PanelHeader(child: controls),
    );
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
}
