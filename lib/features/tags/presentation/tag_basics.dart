import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/song_tags.dart';
import '../domain/tag_draft.dart';
import 'tag_labels.dart';

/// Keep text and IME composing ranges alive when switching tabs or browsing art.
class TagInputs {
  TagInputs(TagDraft draft)
    : fields = {
        for (final field in TagField.values)
          field: TextEditingController(text: draft.text(field)),
      },
      first = TextEditingController(text: draft.first);

  final Map<TagField, TextEditingController> fields;
  final TextEditingController first;
  TextEditingController operator [](TagField field) => fields[field]!;

  void dispose() {
    first.dispose();
    for (final field in fields.values) {
      field.dispose();
    }
  }
}

class TagBasics extends StatelessWidget {
  const TagBasics({
    required this.draft,
    required this.controls,
    required this.cover,
    required this.onChanged,
    super.key,
  });

  final TagDraft draft;
  final TagInputs controls;
  final Widget cover;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final rail = scale.scale(144).clamp(144.0, 206.0);
        final stack = box.maxWidth < rail + 64 + scale.scale(166);
        final width = box.maxWidth - 48 - (stack ? 0 : rail + 16);
        final rows = <List<TagField>>[
          [draft.batch ? TagField.album : TagField.title],
          [TagField.artist, TagField.albumArtist],
          if (draft.batch) ...[
            [TagField.genre],
            [TagField.year, TagField.disc],
          ] else ...[
            [TagField.album, TagField.year],
            if (width >= scale.scale(386))
              [TagField.genre, TagField.track, TagField.disc]
            else ...[
              [TagField.genre],
              [TagField.track, TagField.disc],
            ],
          ],
        ];
        final fields = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, items) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 18),
              if (items.length == 1)
                _field(context, items.first)
              else if (width < scale.scale(320))
                Column(
                  children: [
                    for (final (index, field) in items.indexed) ...[
                      if (index > 0) const SizedBox(height: 18),
                      _field(context, field),
                    ],
                  ],
                )
              else
                Row(
                  children: [
                    for (final (index, field) in items.indexed) ...[
                      if (index > 0) const SizedBox(width: 16),
                      Expanded(
                        flex: items.length == 3 && index == 0 ? 2 : 1,
                        child: _field(context, field),
                      ),
                    ],
                  ],
                ),
            ],
          ],
        );
        return SingleChildScrollView(
          primary: false,
          padding: ShizukuScrollBehavior.contentPadding(
            horizontal: 24,
            top: 24,
            bottom: 8,
          ),
          child: stack
              ? Column(children: [cover, const SizedBox(height: 18), fields])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: rail, child: cover),
                    const SizedBox(width: 16),
                    Expanded(child: fields),
                  ],
                ),
        );
      },
    );
  }

  Widget _field(BuildContext context, TagField field) {
    final s = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final label = tagLabel(s, field);
    final changed = draft.changed(field);
    final mixed = draft.mixed(field);
    final error = draft.invalid?.field == field;
    final accent = error
        ? colors.error
        : changed
        ? colors.primary
        : null;
    final showAction =
        draft.batch && (changed || mixed || draft.text(field) != null);
    const border = OutlineInputBorder();
    return TextField(
      key: ValueKey('edit-tag-${field.name}'),
      controller: controls[field],
      keyboardType:
          const {TagField.track, TagField.disc, TagField.year}.contains(field)
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(
        border: border,
        enabledBorder: accent == null
            ? null
            : border.copyWith(borderSide: BorderSide(color: accent)),
        labelText: label,
        floatingLabelStyle: accent == null ? null : TextStyle(color: accent),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: draft.cleared(field)
            ? s.tagCleared
            : mixed
            ? s.tagMixed
            : draft.batch && !changed && draft.text(field) != null
            ? s.tagKeep
            : null,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 17,
          horizontal: 13,
        ),
        isDense: true,
        suffixIcon: !showAction
            ? null
            : IconButton(
                key: ValueKey('tag-action-${field.name}'),
                tooltip: changed ? s.tagUndo(label) : s.tagClear(label),
                icon: Icon(
                  changed ? Symbols.undo_rounded : Symbols.clear_rounded,
                  size: 18,
                ),
                onPressed: () {
                  if (changed) {
                    draft.undo(field);
                  } else {
                    draft.clear(field);
                  }
                  controls[field].text = draft.text(field) ?? '';
                  onChanged();
                },
              ),
      ),
      onChanged: (text) {
        draft.setText(field, text);
        onChanged();
      },
    );
  }
}

class TagLyrics extends StatelessWidget {
  const TagLyrics({
    required this.lyrics,
    required this.onChanged,
    required this.onImport,
    super.key,
  });
  final TextEditingController lyrics;
  final ValueChanged<String> onChanged;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.tagEmbeddedLyrics,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton.icon(
                onPressed: onImport,
                icon: const Icon(Symbols.file_download_rounded),
                label: Text(s.tagImportLyrics),
              ),
              TextButton(
                onPressed: lyrics.text.isEmpty
                    ? null
                    : () {
                        lyrics.clear();
                        onChanged('');
                      },
                child: Text(s.tagClearLyrics),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TextField(
              key: const ValueKey('edit-tag-lyrics'),
              controller: lyrics,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              onChanged: onChanged,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: s.tagLyrics,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
