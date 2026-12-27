import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/overlay_semantics.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import 'library_prints.dart';

class SongMetadataLinks extends StatelessWidget {
  const SongMetadataLinks({
    required this.track,
    required this.albumWidth,
    required this.genreWidth,
    required this.activate,
    required this.open,
    super.key,
  });

  final TrackSummary track;
  final double albumWidth, genreWidth;
  final ValueChanged<VoidCallback> activate;
  final ValueChanged<LibraryGroup> open;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    Widget column(double width, Widget child) => SizedBox(
      width: width,
      child: Align(alignment: AlignmentDirectional.centerStart, child: child),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        column(
          albumWidth,
          _MetadataLink(
            key: ValueKey('track-album-${track.id}'),
            action: s.openAlbum,
            title: track.album ?? s.unknownAlbum,
            icon: Icon(
              Symbols.album_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 18,
            ),
            onTap: () => activate(() {
              final key = albumKey(track.album, track.path);
              open(LibraryGroup(key, track.album)..add(track));
            }),
          ),
        ),
        if (genreWidth > 0) column(genreWidth, _genre(s)),
      ],
    );
  }

  Widget _genre(AppLocalizations s) {
    final names = tagNames(track.genre);
    final key = ValueKey('track-genre-${track.id}');
    if (names.length == 1) {
      return _MetadataLink(
        key: key,
        action: s.openGenre,
        title: names.first ?? s.unknownGenre,
        icon: _stamp(names.first),
        onTap: () => activate(() => open(LibraryGroup.genre(names.first))),
      );
    }
    return _GenreMenu(
      key: key,
      names: names.whereType<String>().toList(growable: false),
      activate: activate,
      open: open,
    );
  }
}

Widget _stamp(String? name) =>
    SizedBox.square(dimension: 27, child: GenreStamp(name: name));

class _GenreMenu extends StatefulWidget {
  const _GenreMenu({
    required this.names,
    required this.activate,
    required this.open,
    super.key,
  });
  final List<String> names;
  final ValueChanged<VoidCallback> activate;
  final ValueChanged<LibraryGroup> open;

  @override
  State<_GenreMenu> createState() => _GenreMenuState();
}

class _GenreMenuState extends State<_GenreMenu> {
  final _focus = FocusNode();
  final _menu = MenuController();
  String? _selected;

  void _openSelection() {
    final name = _selected;
    _selected = null;
    if (name != null && mounted && widget.names.contains(name)) {
      widget.open(LibraryGroup.genre(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final names = widget.names;
    const maxWidth = 232.0;
    final title = names.length <= 3
        ? names.join(' · ')
        : '${names.take(3).join(' · ')}…';
    final height = (MediaQuery.sizeOf(context).height * .45).clamp(40.0, 336.0);
    Widget entry(int index) {
      final name = names[index];
      return MenuItemButton(
        autofocus: index == 0,
        leadingIcon: _stamp(name),
        onPressed: () {
          if (!mounted) return;
          // Hiding a retained list stops its tickers. Let the menu release
          // its outside-tap region before navigating away from that list.
          _selected = name;
          if (!_menu.isOpen) _openSelection();
        },
        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }

    return OverlayTraversalBoundary(
      child: MenuAnchor(
        controller: _menu,
        onClose: _openSelection,
        childFocusNode: _focus,
        semanticLabel: s.chooseGenre,
        animated: !reduceBrowseMotion(context),
        consumeOutsideTap: true,
        crossAxisUnconstrained: false,
        alignmentOffset: const Offset(0, 4),
        style: MenuStyle(
          maximumSize: WidgetStatePropertyAll(Size(maxWidth, height)),
        ),
        menuChildren: [
          if (names.length > 40)
            SizedBox(
              width: maxWidth,
              height: height - 16,
              child: ScrollConfiguration(
                behavior: const ShizukuScrollBehavior(),
                child: ListView.builder(
                  primary: false,
                  padding: EdgeInsets.zero,
                  itemCount: names.length,
                  itemBuilder: (_, i) => entry(i),
                ),
              ),
            )
          else
            for (var i = 0; i < names.length; i++) entry(i),
        ],
        builder: (context, menu, _) => OverlayTraversalBoundary(
          child: _MetadataLink(
            action: s.chooseGenre,
            expanded: menu.isOpen,
            title: title,
            icon: _stamp(names.first),
            focusNode: _focus,
            onTap: () => widget.activate(menu.isOpen ? menu.close : menu.open),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
}

class _MetadataLink extends StatelessWidget {
  const _MetadataLink({
    required this.title,
    required this.action,
    required this.icon,
    required this.onTap,
    this.focusNode,
    this.expanded,
    super.key,
  });
  final String title;
  final String action;
  final Widget icon;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final label = '$action · $title';
    return Tooltip(
      message: expanded == true ? '' : label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        expanded: expanded,
        child: InkWell(
          onTap: onTap,
          focusNode: focusNode,
          borderRadius: BorderRadius.circular(13),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      semanticsLabel: label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: color),
                    ),
                  ),
                  if (expanded != null)
                    Icon(
                      Symbols.arrow_drop_down_rounded,
                      size: 18,
                      color: color,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
