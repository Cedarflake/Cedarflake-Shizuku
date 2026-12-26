import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/library_controller.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_lists.dart';
import '../motion/browse_motion.dart';
import '../widgets/collection_artwork.dart';

class AlbumPicker extends StatefulWidget {
  const AlbumPicker({
    required this.library,
    required this.onSelect,
    required this.onBack,
    this.tracks = const [],
    super.key,
  });
  final LibraryController library;
  final List<TrackSummary> tracks;
  final ValueChanged<Uint8List> onSelect;
  final VoidCallback onBack;

  @override
  State<AlbumPicker> createState() => _AlbumPickerState();
}

class _AlbumPickerState extends State<AlbumPicker> {
  bool _loading = false;
  bool _error = false;

  Future<void> _select(TrackSummary song) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final bytes = await widget.library.media!.albumCover(song);
      if (mounted) widget.onSelect(bytes);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final tabbed = widget.tracks.isNotEmpty;
    final picker = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: s.goBack,
              onPressed: widget.onBack,
              icon: const Icon(Symbols.arrow_back_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.coverPick,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (tabbed)
          TabBar(
            tabs: [
              Tab(text: s.coverFromPlaylist),
              Tab(text: s.allAlbums),
            ],
          ),
        if (_error)
          Text(
            s.coverLoadError,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_loading) const LinearProgressIndicator(),
        Flexible(
          child: SizedBox(
            height: 340,
            child: tabbed
                ? TabBarView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      Builder(
                        builder: (context) => _covers(context, widget.tracks),
                      ),
                      Builder(
                        builder: (context) =>
                            _covers(context, widget.library.snapshot.tracks),
                      ),
                    ],
                  )
                : _covers(context, widget.library.snapshot.tracks),
          ),
        ),
      ],
    );
    return tabbed
        ? DefaultTabController(
            length: 2,
            animationDuration: reduceBrowseMotion(context)
                ? Duration.zero
                : null,
            child: picker,
          )
        : picker;
  }

  Widget _covers(BuildContext context, List<TrackSummary> tracks) {
    final s = AppLocalizations.of(context);
    final covers = PersonalLists.covers(tracks);
    return covers.isEmpty
        ? Center(child: Text(s.noArtwork))
        : GridView.builder(
            padding: const EdgeInsets.symmetric(vertical: 14),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 124,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: covers.length,
            itemBuilder: (context, index) {
              final song = covers[index];
              return Tooltip(
                message: song.album ?? song.title,
                child: InkWell(
                  key: ValueKey('album-art-${song.id}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _loading ? null : () => _select(song),
                  child: CollectionArtwork(path: song.artworkPath),
                ),
              );
            },
          );
  }
}
