import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_browser.dart';
import '../domain/library_browse.dart';

String sectionName(AppLocalizations s, LibrarySection section) =>
    switch (section) {
      LibrarySection.songs => s.songs,
      LibrarySection.albums => s.albums,
      LibrarySection.artists => s.artists,
      LibrarySection.genres => s.genres,
      LibrarySection.folders => s.folders,
    };

String groupName(AppLocalizations s, LibraryGroup group) =>
    group.title ??
    switch (group.key.section) {
      LibrarySection.albums => s.unknownAlbum,
      LibrarySection.genres => s.unknownGenre,
      _ => s.unknownArtist,
    };

class LibrarySortMenu extends StatelessWidget {
  const LibrarySortMenu({required this.browser, super.key});
  final LibraryBrowser browser;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final current = browser.sort;
    final orderOptions =
        browser.current != null ||
        browser.section == LibrarySection.songs ||
        browser.searching;
    void select(LibrarySort sort) {
      if (!browser.reorder(sort)) {
        AppNotifications.of(context).show(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(s.sortFailed),
          ),
        );
      }
    }

    Widget option(String label, bool checked, VoidCallback pressed) =>
        MenuItemButton(
          leadingIcon: checked
              ? const Icon(Symbols.check_rounded)
              : const SizedBox.square(dimension: 24),
          onPressed: pressed,
          child: Text(label),
        );
    return MenuAnchor(
      alignmentOffset: Offset(
        -MediaQuery.textScalerOf(context).scale(orderOptions ? 92 : 50),
        4,
      ),
      reservedPadding: const EdgeInsets.all(20),
      animated:
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.reduceMotionOf(context),
      menuChildren: [
        if (orderOptions) ...[
          for (final order in TrackOrder.values)
            option(
              switch (order) {
                TrackOrder.title => s.orderTitle,
                TrackOrder.artist => s.orderArtist,
                TrackOrder.album => s.orderAlbum,
                TrackOrder.duration => s.orderDuration,
                TrackOrder.sequence => s.orderSequence,
              },
              current.order == order,
              () => select((order: order, descending: current.descending)),
            ),
          const Divider(height: 1),
        ],
        for (final desc in [false, true])
          option(
            desc ? s.descending : s.ascending,
            current.descending == desc,
            () => select((order: current.order, descending: desc)),
          ),
      ],
      builder: (context, menu, _) => IconButton(
        key: const ValueKey('library-sort'),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        tooltip: s.librarySort,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Symbols.sort_rounded),
      ),
    );
  }
}

class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    required this.browser,
    required this.onPlay,
    super.key,
  });
  final LibraryBrowser browser;
  final ValueChanged<LibrarySelection>? onPlay;
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final path = browser.path;
    final results = browser.results;
    final tracks = browser.current?.key.section == LibrarySection.folders
        ? results.descendants
        : results.songs;
    final enabled =
        onPlay != null &&
        !browser.loading &&
        !browser.failed &&
        tracks.any((t) => t.playable);
    return LayoutBuilder(
      builder: (context, box) {
        final full =
            box.maxWidth >=
            560 * MediaQuery.textScalerOf(context).scale(14) / 14;
        Widget play(bool shuffle) {
          final icon = Icon(
            shuffle ? Symbols.shuffle_rounded : Symbols.play_arrow_rounded,
          );
          final label = shuffle ? s.shufflePlayback : s.playAll;
          void start() {
            final first = tracks.firstWhere((t) => t.playable);
            onPlay!((tracks: tracks, selected: first, shuffle: shuffle));
          }

          final key = ValueKey(
            shuffle ? 'collection-shuffle' : 'collection-play',
          );
          return full
              ? TextButton.icon(
                  key: key,
                  onPressed: enabled ? start : null,
                  icon: icon,
                  label: Text(label, maxLines: 1),
                )
              : IconButton(
                  key: key,
                  onPressed: enabled ? start : null,
                  tooltip: label,
                  icon: icon,
                );
        }

        return Row(
          children: [
            IconButton(
              key: const ValueKey('collection-back'),
              onPressed: () => browser.backTo(path.length - 1),
              tooltip: s.goBack,
              icon: const Icon(Symbols.arrow_back_rounded),
            ),
            Expanded(child: _Breadcrumbs(browser: browser)),
            play(false),
            play(true),
          ],
        );
      },
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.browser});
  final LibraryBrowser browser;
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final path = browser.path;
    final label = groupName(s, path.last);
    final hasChildren =
        path.last.key.section == LibrarySection.folders &&
        !browser.loading &&
        !browser.failed &&
        browser.results.groups.isNotEmpty;
    final crumbs = [
      browser.searching ? s.searchResults : sectionName(s, browser.section),
      for (final g in path.take(path.length - 1)) groupName(s, g),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxWidth - (hasChildren ? 48 : 0);
        final expanded = available >= 350 && crumbs.length <= 2;
        final showAncestors = available >= 118;
        return Row(
          children: [
            if (showAncestors) ...[
              if (expanded)
                for (final (i, name) in crumbs.indexed) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .24),
                    child: TextButton(
                      onPressed: () => browser.backTo(i),
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  const Icon(Symbols.chevron_right_rounded, size: 16),
                ]
              else
                MenuAnchor(
                  menuChildren: [
                    for (final (i, name) in crumbs.indexed)
                      MenuItemButton(
                        onPressed: () => browser.backTo(i),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  builder: (context, menu, _) => IconButton(
                    tooltip: s.moreFolders,
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                    icon: const Icon(Symbols.more_horiz_rounded),
                  ),
                ),
            ],
            Flexible(
              child: Tooltip(
                message: path.last.key.directory ?? label,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            if (hasChildren) _SubfolderMenu(browser: browser),
          ],
        );
      },
    );
  }
}

class _SubfolderMenu extends StatelessWidget {
  const _SubfolderMenu({required this.browser});
  final LibraryBrowser browser;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final folders = browser.results.groups;
    final parent = browser.current;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = (340 * scale).clamp(
      0.0,
      MediaQuery.sizeOf(context).width - 40,
    );

    Widget entry(LibraryGroup folder) {
      final name = groupName(s, folder);
      return MenuItemButton(
        leadingIcon: Icon(
          folder.unavailable
              ? Symbols.folder_off_rounded
              : Symbols.folder_rounded,
        ),
        onPressed: () {
          if (context.mounted &&
              identical(browser.current, parent) &&
              identical(browser.results.groups, folders)) {
            browser.open(folder);
          }
        },
        trailingIcon: Builder(
          builder: (context) => IconButton(
            tooltip: s.openInExplorer,
            icon: const Icon(Symbols.open_in_new_rounded, size: 18),
            onPressed: () {
              MenuController.maybeOf(context)?.close();
              ExplorerActions.show(
                context,
                folder.key.directory!,
                folder: true,
              );
            },
          ),
        ),
        child: Tooltip(
          message: name,
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
    }

    return MenuAnchor(
      key: ValueKey(parent!.key),
      animated:
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.reduceMotionOf(context),
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll(Size(width, double.infinity)),
      ),
      menuChildren: [
        // Avoid measuring thousands of menu rows just to size the dropdown.
        if (folders.length > 40)
          SizedBox(
            width: width,
            height: (MediaQuery.sizeOf(context).height * .45).clamp(0.0, 400.0),
            child: ListView.builder(
              primary: false,
              padding: EdgeInsets.zero,
              itemCount: folders.length,
              itemBuilder: (_, index) => entry(folders[index]),
            ),
          )
        else
          for (final folder in folders) entry(folder),
      ],
      builder: (context, menu, _) => IconButton(
        key: const ValueKey('collection-subfolders'),
        tooltip: s.subfolders,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Symbols.keyboard_arrow_down_rounded, size: 20),
      ),
    );
  }
}
