import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../library/application/library_controller.dart';
import '../../library/presentation/widgets/collection_artwork.dart';
import '../application/tag_edit_controller.dart';

class TagCover extends StatelessWidget {
  const TagCover({
    required this.library,
    required this.editor,
    required this.onPick,
    required this.onChoose,
    required this.onExport,
    required this.onChanged,
    super.key,
  });
  final LibraryController library;
  final TagEditController editor;
  final VoidCallback onPick;
  final VoidCallback onChoose;
  final ValueChanged<Uint8List> onExport;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final draft = editor.draft!;
    final canPick = library.media != null;
    final bytes = draft.coverChanged
        ? draft.artwork
        : draft.batch
        ? null
        : draft.originals.single?.artwork;
    final image = draft.batch && !draft.coverChanged
        ? PlaylistArtwork(library: library, tracks: editor.tracks, radius: 16)
        : CollectionArtwork(bytes: bytes, radius: 16);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: s.coverChoose,
          child: InkWell(
            key: const ValueKey('tag-cover'),
            borderRadius: BorderRadius.circular(16),
            onTap: canPick ? onChoose : null,
            child: SizedBox.square(dimension: 144, child: image),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: canPick ? onPick : null,
          child: Text(s.coverPick, textAlign: TextAlign.center),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (!draft.batch)
              IconButton(
                tooltip: s.coverSaveAs,
                icon: const Icon(Symbols.file_download_rounded),
                onPressed: !canPick || bytes == null
                    ? null
                    : () => onExport(bytes),
              ),
            if (draft.coverChanged)
              IconButton(
                tooltip: s.tagUndo(s.tagArtwork),
                icon: const Icon(Symbols.undo_rounded),
                onPressed: () {
                  draft.undoCover();
                  onChanged();
                },
              ),
            if (!draft.coverChanged || draft.hasArtwork)
              IconButton(
                tooltip: s.coverRemove,
                icon: const Icon(Symbols.delete_rounded),
                onPressed: !draft.hasArtwork
                    ? null
                    : () {
                        draft.cover(null, null);
                        onChanged();
                      },
              ),
          ],
        ),
      ],
    );
  }
}
