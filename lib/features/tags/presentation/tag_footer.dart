import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/tag_edit_controller.dart';
import '../domain/song_tags.dart';
import 'tag_labels.dart';

class TagFooter extends StatelessWidget {
  const TagFooter({
    required this.editor,
    required this.message,
    required this.error,
    required this.selecting,
    required this.onSave,
    required this.onClose,
    super.key,
  });
  final TagEditController editor;
  final String? message;
  final bool error;
  final bool selecting;
  final VoidCallback onSave;
  final VoidCallback onClose;

  (String, bool) _status(AppLocalizations s) {
    final draft = editor.draft;
    if (editor.stopping) return (s.tagStopAfterCurrent, false);
    if (editor.saving) {
      return (s.tagSaving(editor.current, editor.total), false);
    }
    if (editor.loading || draft == null) {
      return (s.tagOpening(editor.current, editor.total), false);
    }
    if (editor.refreshNeeded) return (s.tagRefreshFailed, true);
    if (message != null) return (message!, error);
    if (draft.invalid case final invalid?) {
      final field = invalid.field;
      if (invalid.error == TagFailure.tooLarge) {
        return (s.tagValueTooLong(tagLabel(s, field)), true);
      }
      return (
        switch (field) {
          TagField.year => s.tagYearHint,
          TagField.track
              when draft.numbered &&
                  TagField.track.validate(draft.first) == null =>
            s.tagNumberLimit,
          TagField.disc || TagField.track => s.tagNumberError,
          _ => s.tagInvalidField(tagLabel(s, field)),
        },
        true,
      );
    }
    if (!draft.batch) {
      if (editor.failure(0) case final failure?) {
        return (tagError(s, failure), true);
      }
    }
    if (editor.failed > 0) return (s.tagPartial(editor.failed), true);
    if (editor.skipped == editor.tracks.length) return (s.tagSkippedOnly, true);
    if (draft.batch) {
      final summary = [
        if (draft.pending.isNotEmpty)
          s.tagPlanned(draft.pending.length, draft.fieldCount),
        if (editor.skipped > 0)
          s.tagNotEditable(editor.skipped)
        else if (editor.saved > 0)
          s.tagSaved(editor.saved),
      ];
      return (summary.join(' · '), false);
    }
    return ('', false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (status, danger) = _status(s);
    final close = editor.saved > 0 || editor.skipped == editor.tracks.length;
    final saving = editor.saving;
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!editor.loading && !saving)
          TextButton(
            onPressed: selecting ? null : onClose,
            child: Text(
              close
                  ? MaterialLocalizations.of(context).closeButtonLabel
                  : s.libraryCancel,
            ),
          ),
        const SizedBox(width: 8),
        if (saving || editor.loading)
          TextButton(
            onPressed: editor.stopping
                ? null
                : saving
                ? editor.stop
                : onClose,
            child: Text(s.stopScan),
          )
        else if (editor.skipped < editor.tracks.length)
          FilledButton(
            key: const ValueKey('tag-save'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(76, 40),
              visualDensity: VisualDensity.standard,
            ),
            onPressed: !selecting && editor.canSave ? onSave : null,
            child: Text(editor.failed > 0 ? s.retry : s.saveChanges),
          ),
      ],
    );
    final label = Text(
      status,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: danger
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (saving || (editor.loading && editor.total > 1))
          LinearProgressIndicator(
            value: editor.total > 1
                ? (editor.current - 1) / editor.total
                : null,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: LayoutBuilder(
            builder: (context, box) {
              if (status.isNotEmpty &&
                  box.maxWidth < MediaQuery.textScalerOf(context).scale(425)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: buttons,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: label),
                  buttons,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
