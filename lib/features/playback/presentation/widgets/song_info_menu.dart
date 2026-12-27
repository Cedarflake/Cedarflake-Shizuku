import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../app/presentation/overlay_semantics.dart';
import '../../../../app/presentation/song_information.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/playback_state.dart';

class SongInfoSelection extends StatefulWidget {
  const SongInfoSelection({
    required this.track,
    required this.title,
    required this.artist,
    required this.album,
    required this.child,
    super.key,
  });

  final PlaybackTrack? track;
  final String title;
  final String? artist;
  final String? album;
  final Widget child;

  @override
  State<SongInfoSelection> createState() => _SongInfoSelectionState();
}

class _SongInfoSelectionState extends State<SongInfoSelection> {
  final _menu = MenuController();
  Offset _anchor = Offset.zero;
  VoidCallback? _copySelection;

  Widget _showMenu(BuildContext overlay, SelectableRegionState region) {
    final position = region.contextMenuAnchors.primaryAnchor;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !overlay.mounted || !region.mounted) return;
      final box = context.findRenderObject()! as RenderBox;
      final copy = region.contextMenuButtonItems
          .where((item) => item.kind == ContextMenuButtonKind.copy)
          .firstOrNull;
      region.hideToolbar();
      setState(() {
        _anchor = box.globalToLocal(position);
        _copySelection = copy?.onPressed;
      });
      // An explicit open(position:) skips MenuAnchor's upward animation.
      _menu.open();
    });
    return const SizedBox.shrink();
  }

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      if (!mounted) return;
      AppNotifications.of(context).show(
        SnackBar(content: Text(AppLocalizations.of(context).copyUnavailable)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.track;
    if (song == null) return widget.child;
    return SelectionArea(
      contextMenuBuilder: _showMenu,
      child: Stack(
        children: [
          widget.child,
          // Keep menu focus inside the selection without selecting menu labels.
          Positioned(
            left: _anchor.dx,
            top: _anchor.dy,
            child: SelectionContainer.disabled(
              child: OverlayTraversalBoundary(
                child: MenuAnchor(
                  controller: _menu,
                  style: const MenuStyle(alignment: Alignment.topLeft),
                  animated:
                      !MediaQuery.disableAnimationsOf(context) &&
                      !MediaQuery.reduceMotionOf(context),
                  menuChildren: _commands(context, song),
                  // A zero-sized anchor drops the menu from the Windows tree.
                  child: const SizedBox.square(dimension: 1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _commands(BuildContext context, PlaybackTrack song) {
    final s = AppLocalizations.of(context);
    final artist = widget.artist?.trim();
    final album = widget.album?.trim();
    final fields = [
      widget.title,
      if (artist != null && artist.isNotEmpty) artist,
      if (album != null && album.isNotEmpty) album,
    ];

    Widget copyItem(IconData icon, String label, String value) =>
        MenuItemButton(
          leadingIcon: Icon(icon),
          onPressed: () => _copy(value),
          child: Text(label),
        );

    return [
      if (_copySelection != null) ...[
        MenuItemButton(
          leadingIcon: const Icon(Symbols.content_copy_rounded),
          onPressed: _copySelection,
          child: Text(MaterialLocalizations.of(context).copyButtonLabel),
        ),
        const Divider(height: 1),
      ],
      SongInformation.item(context, song),
      ExplorerActions.item(context, song.path, trackId: song.id),
      copyItem(
        Symbols.description_rounded,
        s.copySongInfo,
        fields
            .map((part) => part.replaceAll(RegExp(r'[\r\n]+'), ' ').trim())
            .join(' - '),
      ),
      copyItem(Symbols.music_note_rounded, s.copySongTitle, widget.title),
      if (artist != null && artist.isNotEmpty)
        copyItem(Symbols.artist_rounded, s.copyArtistName, artist),
      if (album != null && album.isNotEmpty)
        copyItem(Symbols.album_rounded, s.copyAlbumName, album),
    ];
  }
}
