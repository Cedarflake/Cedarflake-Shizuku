import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/playback_state.dart';

class SongInfoSelection extends StatelessWidget {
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

  Future<void> _copy(BuildContext context, String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      if (!context.mounted) return;
      AppNotifications.of(context).show(
        SnackBar(content: Text(AppLocalizations.of(context).copyUnavailable)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = track;
    if (song == null) return child;
    return SelectionArea(
      contextMenuBuilder: (_, region) {
        final strings = AppLocalizations.of(context);
        final credit = artist?.trim();
        final record = album?.trim();
        final fields = [
          title,
          if (credit != null && credit.isNotEmpty) credit,
          if (record != null && record.isNotEmpty) record,
        ];
        final summary = fields
            .map((part) => part.replaceAll(RegExp(r'[\r\n]+'), ' ').trim())
            .join(' - ');

        ContextMenuButtonItem action(String label, VoidCallback run) =>
            ContextMenuButtonItem(
              label: label,
              onPressed: () {
                region.hideToolbar();
                if (context.mounted) run();
              },
            );

        final menu = _SongInfoToolbar(
          anchor: region.contextMenuAnchors.primaryAnchor,
          selection: region.contextMenuButtonItems,
          actions: [
            action(
              strings.openInExplorer,
              () => ExplorerActions.show(context, song.path, trackId: song.id),
            ),
            action(strings.copySongInfo, () => _copy(context, summary)),
            action(strings.copySongTitle, () => _copy(context, title)),
            if (credit != null && credit.isNotEmpty)
              action(strings.copyArtistName, () => _copy(context, credit)),
            if (record != null && record.isNotEmpty)
              action(strings.copyAlbumName, () => _copy(context, record)),
          ],
        );
        return TapRegion(
          onTapOutside: (_) => region.hideToolbar(),
          child: menu,
        );
      },
      child: child,
    );
  }
}

// The desktop toolbar in material_ui 1.12 fixes its width at 222dp. Retain
// its buttons and positioning while sizing the surface to the longest action.
class _SongInfoToolbar extends StatelessWidget {
  const _SongInfoToolbar({
    required this.anchor,
    required this.selection,
    required this.actions,
  });
  final Offset anchor;
  final List<ContextMenuButtonItem> selection;
  final List<ContextMenuButtonItem> actions;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context) + const EdgeInsets.all(8);
    Widget button(ContextMenuButtonItem item) =>
        DesktopTextSelectionToolbarButton(
          onPressed: item.onPressed,
          child: Text(
            AdaptiveTextSelectionToolbar.getButtonLabel(context, item),
            style: Theme.of(context).textTheme.bodyMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
    return Padding(
      padding: insets,
      child: CustomSingleChildLayout(
        delegate: DesktopTextSelectionToolbarLayoutDelegate(
          anchor: Offset(
            (anchor.dx - insets.left).clamp(0.0, double.infinity),
            (anchor.dy - insets.top).clamp(0.0, double.infinity),
          ),
        ),
        child: Material(
          borderRadius: BorderRadius.circular(7),
          clipBehavior: Clip.antiAlias,
          elevation: 1,
          type: MaterialType.card,
          child: ScrollConfiguration(
            behavior: const ShizukuScrollBehavior(showScrollbars: false),
            child: SingleChildScrollView(
              primary: false,
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selection.isNotEmpty) ...[
                      ...selection.map(button),
                      const Divider(height: 1),
                    ],
                    ...actions.map(button),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
