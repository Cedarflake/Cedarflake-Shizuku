import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_browser.dart';
import '../domain/library_browse.dart';
import 'song_actions.dart';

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
        browser.current != null || browser.sortScope == LibrarySection.songs;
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

    return SongSortMenu(
      current: current,
      orderOptions: orderOptions,
      select: select,
    );
  }
}

class SongSortMenu extends StatelessWidget {
  const SongSortMenu({
    super.key,
    required this.current,
    required this.select,
    this.orderOptions = true,
    this.restoreFavoriteOrder,
  });
  final VoidCallback? restoreFavoriteOrder;
  final LibrarySort? current;
  final ValueChanged<LibrarySort> select;
  final bool orderOptions;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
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
        if (restoreFavoriteOrder case final restore?)
          option(s.favoriteOrder, current == null, restore),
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
              current?.order == order,
              () => select((
                order: order,
                descending: current?.descending ?? false,
              )),
            ),
          if (current != null) const Divider(height: 1),
        ],
        if (current case final sort?)
          for (final desc in [false, true])
            option(
              desc ? s.descending : s.ascending,
              sort.descending == desc,
              () => select((order: sort.order, descending: desc)),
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
    this.count,
    super.key,
  });
  final LibraryBrowser browser;
  final ValueChanged<LibrarySelection>? onPlay;
  final Widget? count;
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final path = browser.path;
    return LayoutBuilder(
      builder: (context, box) {
        final actions = SongActions.of(context);
        final tracks = browser.results.descendants.isEmpty
            ? browser.results.songs
            : browser.results.descendants;
        final album = browser.current?.key.section == LibrarySection.albums;
        final saved =
            tracks.isNotEmpty &&
            actions.library.snapshot.personal.savedAlbumTracks.contains(
              tracks.first.id,
            );
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // Keep space for the path after the rail, queue and trailing actions.
        final showCount = count != null && box.maxWidth >= 320 + 180 * scale;
        final full = box.maxWidth >= (count == null ? 640 : 750) * scale;
        Widget play(bool shuffle) {
          final icon = Icon(
            shuffle ? Symbols.shuffle_rounded : Symbols.play_arrow_rounded,
          );
          final label = shuffle ? s.shufflePlayback : s.playAll;
          final selection = browser.selectAll(shuffle: shuffle);
          final enabled = onPlay != null && selection != null;
          void start() => onPlay!(selection!);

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
            if (showCount) ?count,
            play(false),
            play(true),
            if (album && tracks.isNotEmpty)
              IconButton(
                tooltip: saved ? s.unsaveAlbum : s.saveAlbum,
                onPressed: () => actions.favorite(context, tracks, album: true),
                icon: Icon(Symbols.favorite_rounded, fill: saved ? 1 : 0),
              ),
            if (tracks.isNotEmpty && actions.addToPlaylist != null)
              IconButton(
                tooltip: s.addToPlaylist,
                onPressed: () => actions.addToPlaylist!(context, tracks),
                icon: const Icon(Symbols.playlist_add_rounded),
              ),
          ],
        );
      },
    );
  }
}

const _arrowSize = 20.0;
const _pathButtonSize = 40.0;
const _pathInset = (_pathButtonSize - _arrowSize) / 2;

Widget _pathArrow(BuildContext context, {required bool down}) => Icon(
  down
      ? Symbols.keyboard_arrow_down_rounded
      : Symbols.keyboard_arrow_right_rounded,
  size: _arrowSize,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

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
        final available = box.maxWidth - (hasChildren ? _pathButtonSize : 0);
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final expanded =
            crumbs.length <= 2 &&
            available >= (crumbs.length == 1 ? 270 : 350) * scale;
        final showAncestors = available >= 118;
        return Row(
          children: [
            if (showAncestors) ...[
              if (expanded)
                for (final (i, name) in crumbs.indexed) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .24),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, _pathButtonSize),
                        padding: const EdgeInsets.symmetric(
                          horizontal: _pathInset,
                        ),
                        visualDensity: VisualDensity.standard,
                      ),
                      onPressed: () => browser.backTo(i),
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  _pathArrow(context, down: false),
                ]
              else
                _PathMenu(browser: browser, rootLabel: crumbs.first),
            ],
            if (expanded) const SizedBox(width: _pathInset),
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
            if (hasChildren) _PathMenu(browser: browser),
          ],
        );
      },
    );
  }
}

class _PathMenu extends StatelessWidget {
  const _PathMenu({required this.browser, this.rootLabel});
  final LibraryBrowser browser;
  final String? rootLabel;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final current = browser.path.last;
    final parents = rootLabel != null;
    final groups = browser.results.groups;
    // The first ancestor returns to the destination root or search.
    final entries = parents
        ? <LibraryGroup?>[null, ...browser.path.take(browser.path.length - 1)]
        : groups;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final size = MediaQuery.sizeOf(context);
    final width = (340 * scale).clamp(0.0, size.width - 40);
    final height = (size.height * .45).clamp(0.0, 336.0);
    const padding = EdgeInsets.symmetric(vertical: 8);

    Widget entry(int index) {
      final group = entries[index];
      final name = group == null ? rootLabel! : groupName(s, group);
      final directory = group?.key.directory;
      final icon = switch (group) {
        null when browser.searching => Symbols.search_rounded,
        null => switch (browser.section) {
          LibrarySection.songs => Symbols.music_note_rounded,
          LibrarySection.albums => Symbols.album_rounded,
          LibrarySection.artists => Symbols.artist_rounded,
          LibrarySection.genres => Symbols.piano_rounded,
          LibrarySection.folders => Symbols.folder_rounded,
        },
        LibraryGroup(unavailable: true) when !parents =>
          Symbols.folder_off_rounded,
        _ => Symbols.folder_rounded,
      };
      return _PathMenuItem(
        key: ValueKey(group?.key),
        name: name,
        icon: icon,
        directory: directory,
        onPressed: () {
          if (!context.mounted || !identical(browser.current, current)) return;
          if (parents) {
            browser.backTo(index);
          } else if (identical(browser.results.groups, groups)) {
            browser.open(group!);
          }
        },
      );
    }

    return MenuAnchor(
      key: ValueKey((current.key, parents)),
      animated:
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.reduceMotionOf(context),
      crossAxisUnconstrained: false,
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(padding),
        maximumSize: WidgetStatePropertyAll(Size(width, height)),
      ),
      menuChildren: [
        // Use a lazy list for large collections. Both paths share the same height cap.
        if (entries.length > 40)
          SizedBox(
            width: width,
            height: height - padding.vertical,
            child: ScrollConfiguration(
              behavior: const ShizukuScrollBehavior(),
              child: ListView.builder(
                primary: false,
                padding: EdgeInsets.zero,
                itemCount: entries.length,
                itemBuilder: (_, index) => entry(index),
              ),
            ),
          )
        else
          for (var i = 0; i < entries.length; i++) entry(i),
      ],
      builder: (context, menu, _) => IconButton(
        key: ValueKey(
          parents ? 'collection-ancestors' : 'collection-subfolders',
        ),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(_pathButtonSize),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        tooltip: parents ? s.moreFolders : s.subfolders,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: parents
            ? const Icon(Symbols.more_horiz_rounded)
            : _pathArrow(context, down: true),
      ),
    );
  }
}

class _PathMenuItem extends StatefulWidget {
  const _PathMenuItem({
    required this.name,
    required this.icon,
    required this.directory,
    required this.onPressed,
    super.key,
  });

  final String name;
  final IconData icon;
  final String? directory;
  final VoidCallback onPressed;

  @override
  State<_PathMenuItem> createState() => _PathMenuItemState();
}

class _PathMenuItemState extends State<_PathMenuItem> {
  bool _hovered = false;
  bool _keyboardFocused = false;

  @override
  Widget build(BuildContext context) {
    final directory = widget.directory;
    // MenuItemButton.onHover only fires on pointer motion, not on scrolling.
    return MouseRegion(
      onEnter: (_) => setState(() {
        _hovered = true;
        _keyboardFocused = false;
      }),
      onExit: (_) => setState(() => _hovered = false),
      child: MenuItemButton(
        leadingIcon: Icon(widget.icon),
        onPressed: widget.onPressed,
        // MenuItemButton also requests focus on hover and retains it after exit.
        onFocusChange: (focused) => setState(() {
          _keyboardFocused = focused && !_hovered;
        }),
        trailingIcon: directory == null
            ? null
            : SizedBox.square(
                dimension: 40,
                child: !_hovered && !_keyboardFocused
                    ? null
                    : IconButton(
                        tooltip: AppLocalizations.of(context).openInExplorer,
                        icon: const Icon(
                          Symbols.arrow_outward_rounded,
                          size: 20,
                        ),
                        onPressed: () {
                          MenuController.maybeOf(context)?.close();
                          ExplorerActions.show(
                            context,
                            directory,
                            folder: true,
                          );
                        },
                      ),
              ),
        child: Tooltip(
          message: widget.name,
          child: Text(
            widget.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
