import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../library/presentation/widgets/collection_artwork.dart';
import '../application/tag_edit_controller.dart';
import '../domain/song_tags.dart';
import 'tag_labels.dart';

class TagNumbering extends StatelessWidget {
  const TagNumbering({
    required this.editor,
    required this.start,
    required this.onChanged,
    required this.playlistOrder,
    super.key,
  });
  final TagEditController editor;
  final TextEditingController start;
  final VoidCallback onChanged;
  final bool playlistOrder;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final draft = editor.draft!;
    final scale = MediaQuery.textScalerOf(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 24, 12),
          child: Row(
            children: [
              Expanded(
                child: SwitchListTile(
                  key: const ValueKey('tag-numbering'),
                  value: draft.numbered,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: Text(
                    playlistOrder ? s.tagInOrder : s.tagInList,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onChanged: (v) {
                    draft.numbering(enabled: v);
                    onChanged();
                  },
                ),
              ),
              SizedBox(
                width: scale.scale(122).clamp(122.0, 185.0),
                child: TextField(
                  key: const ValueKey('tag-start'),
                  controller: start,
                  enabled: draft.numbered,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: s.tagStart,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) {
                    draft.numbering(start: v);
                    onChanged();
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(child: TagPreview(editor: editor)),
      ],
    );
  }
}

/// The same patch provides preview values and the write payload.
class TagPreview extends StatelessWidget {
  const TagPreview({required this.editor, this.open, super.key});
  final TagEditController editor;
  final ValueChanged<int>? open;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final draft = editor.draft!;
    final pending = draft.pending;
    final numbering = open == null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textScale = MediaQuery.textScalerOf(context);
    final compact = textScale.scale(14) > 18;
    return ListView.separated(
      key: PageStorageKey(('tag-preview', numbering)),
      primary: false,
      padding: ShizukuScrollBehavior.contentPadding(
        horizontal: 24,
        top: numbering ? 0 : 16,
        bottom: 4,
      ),
      itemCount: editor.tracks.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final song = editor.tracks[i];
        final doc = draft.originals[i];
        final status = editor.failure(i);
        final diff = pending[i];
        final values = diff?.values;
        final count =
            (values?.length ?? 0) +
            (diff?.artwork != null || diff?.removeArtwork == true ? 1 : 0);
        final field = values?.keys.firstOrNull;
        final before = doc?[TagField.track] ?? '—';
        final after = values?[TagField.track];
        String? summary;
        String? note;
        var danger = false;
        if (editor.needsRefresh(i)) {
          summary = s.tagRefreshFailed;
        } else if (draft.finished(i)) {
          note = s.tagDone;
        } else if (status != null) {
          summary = tagError(s, status);
          danger = true;
        }
        final inspect = !numbering && count > 0;
        if (numbering && summary == null && note == null) {
          note = after != null
              ? '$before  →  $after'
              : draft.numbered
              ? '${s.tagSame}   $before'
              : before;
        } else if (!numbering && summary == null && note == null) {
          if (field != null) {
            summary =
                '${tagLabel(s, field)}   ${doc?[field] ?? s.tagEmpty}  →  ${values![field] ?? s.tagCleared}';
          } else if (diff != null) {
            summary = diff.removeArtwork
                ? s.tagClear(s.tagArtwork)
                : s.tagNewCover;
          } else {
            summary = song.artist ?? s.unknownArtist;
            note = s.tagUnchanged;
          }
        }
        return ListTile(
          key: ValueKey('tag-preview-${song.id}'),
          contentPadding: EdgeInsets.zero,
          minTileHeight: 56,
          onTap: inspect ? () => open!(i) : null,
          leading: SizedBox.square(
            dimension: numbering ? 34 : 40,
            child: CollectionArtwork(path: song.artworkPath, radius: 8),
          ),
          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: summary == null
              ? null
              : Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: danger ? colors.error : colors.onSurfaceVariant,
                  ),
                ),
          trailing: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 148 : 158),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (note != null || inspect)
                    Text(
                      note ?? s.tagChangeCount(count),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: inspect || numbering && after != null
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  if (inspect)
                    Icon(
                      Symbols.chevron_right_rounded,
                      color: colors.primary,
                      size: 20,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class TagDifferences extends StatelessWidget {
  const TagDifferences({
    required this.editor,
    required this.index,
    required this.onBack,
    super.key,
  });
  final TagEditController editor;
  final int index;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final draft = editor.draft!;
    final original = draft.originals[index]!;
    final song = editor.tracks[index];
    final patch = draft.pending[index]!;
    final s = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    Widget value(String? v, {bool after = false}) => Tooltip(
      message: v ?? (after ? s.tagCleared : s.tagEmpty),
      child: Text(
        v ?? (after ? s.tagCleared : s.tagEmpty),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: after ? colors.primary : colors.onSurfaceVariant),
      ),
    );
    Widget art(Widget child) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox.square(dimension: 42, child: child),
    );
    Widget row(String name, Widget before, Widget after) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(name)),
          Expanded(flex: 3, child: before),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(
              Symbols.arrow_forward_rounded,
              color: colors.onSurfaceVariant,
              size: 18,
            ),
          ),
          Expanded(flex: 3, child: after),
        ],
      ),
    );
    return Column(
      children: [
        ListTile(
          leading: IconButton(
            tooltip: s.goBack,
            onPressed: onBack,
            icon: const Icon(Symbols.arrow_back_rounded),
          ),
          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Tooltip(
            message: song.path,
            child: Text(
              song.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            primary: false,
            padding: ShizukuScrollBehavior.contentPadding(
              horizontal: 24,
              bottom: 8,
            ),
            children: [
              for (final entry in patch.values.entries)
                row(
                  tagLabel(s, entry.key),
                  value(original[entry.key]),
                  value(entry.value, after: true),
                ),
              if (patch.artwork != null || patch.removeArtwork)
                row(
                  s.tagArtwork,
                  original.artworkKey == null
                      ? value(null)
                      : song.artworkPath == null
                      ? value(s.tagOriginalCover)
                      : art(CollectionArtwork(path: song.artworkPath)),
                  patch.removeArtwork
                      ? value(null, after: true)
                      : art(CollectionArtwork(bytes: patch.artwork)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
