import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/library_browser.dart';
import '../domain/library_browse.dart';
import 'collection_header.dart';

class LibrarySearchBar extends StatefulWidget {
  const LibrarySearchBar({
    required this.controller,
    required this.browser,
    super.key,
  });
  final LibraryBrowser browser;
  final TextEditingController controller;

  @override
  State<LibrarySearchBar> createState() => _LibrarySearchBarState();
}

class _LibrarySearchBarState extends State<LibrarySearchBar> {
  final _input = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _resumeEditing() {
    if (!mounted) return;
    final controller = widget.controller;
    final value = controller.value;
    _input.requestFocus();
    // Windows selects the entire query when the field regains focus.
    FocusManager.instance.applyFocusChangesIfNeeded();
    if (_input.hasFocus &&
        value.composing.isCollapsed &&
        controller.text == value.text) {
      controller.selection = value.selection.isValid
          ? value.selection
          : TextSelection.collapsed(offset: value.text.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final browser = widget.browser;
    final strings = AppLocalizations.of(context);
    void clear() {
      controller.clear();
      _input.requestFocus();
    }

    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 345;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (box.maxWidth - 36).clamp(0.0, 600.0),
          ),
          child: ListenableBuilder(
            listenable: Listenable.merge([controller, browser]),
            builder: (context, _) => CallbackShortcuts(
              bindings: {
                if (controller.text.isNotEmpty &&
                    controller.value.composing.isCollapsed)
                  const SingleActivator(LogicalKeyboardKey.escape): clear,
              },
              child: SearchBar(
                key: const ValueKey('library-search'),
                controller: controller,
                focusNode: _input,
                constraints: const BoxConstraints(minHeight: 44, maxHeight: 44),
                elevation: const WidgetStatePropertyAll(0),
                padding: const WidgetStatePropertyAll(
                  EdgeInsetsDirectional.only(start: 8, end: 4),
                ),
                leading: const SizedBox.square(
                  dimension: 40,
                  child: Center(child: Icon(Symbols.search_rounded)),
                ),
                hintText: narrow
                    ? strings.shortSearch
                    : strings.searchFor(
                        sectionName(strings, browser.searchType),
                      ),
                trailing: [
                  if (controller.text.isNotEmpty)
                    IconButton(
                      tooltip: strings.clearSearch,
                      icon: const Icon(Symbols.close_rounded),
                      onPressed: clear,
                    ),
                  _SearchMenu(browser: browser, focusInput: _resumeEditing),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchMenu extends StatelessWidget {
  const _SearchMenu({required this.browser, required this.focusInput});
  final LibraryBrowser browser;
  final VoidCallback focusInput;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final local = browser.searchScope != null;
    final selected = sectionName(s, browser.searchType);
    final scope = browser.searchOrigin;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;

    Widget choice(
      String key,
      String label,
      IconData icon,
      bool checked,
      VoidCallback select,
    ) {
      return Semantics(
        checked: checked,
        inMutuallyExclusiveGroup: true,
        child: MenuItemButton(
          key: ValueKey(key),
          onPressed: () {
            select();
            focusInput();
          },
          leadingIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 8,
                child: checked
                    ? const Icon(Symbols.circle_rounded, size: 6, fill: 1)
                    : null,
              ),
              const SizedBox(width: 12),
              Icon(icon, size: 20),
            ],
          ),
          child: Text(label),
        ),
      );
    }

    return MenuAnchor(
      crossAxisUnconstrained: false,
      alignmentOffset: Offset(-104 * scale, 6),
      reservedPadding: const EdgeInsets.all(16),
      semanticLabel: s.filterSearch,
      animated:
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.reduceMotionOf(context),
      menuChildren: [
        for (final type in LibrarySection.values)
          choice(
            'search-${type.name}',
            sectionName(s, type),
            switch (type) {
              LibrarySection.songs => Symbols.music_note_rounded,
              LibrarySection.albums => Symbols.album_rounded,
              LibrarySection.artists => Symbols.artist_rounded,
              LibrarySection.genres => Symbols.piano_rounded,
              LibrarySection.folders => Symbols.folder_rounded,
            },
            type == browser.searchType,
            () => browser.filterSearch(type: type),
          ),
        if (scope != null) ...[
          const Divider(height: 1),
          choice(
            'search-current',
            s.searchHere,
            Symbols.my_location_rounded,
            local,
            () => browser.filterSearch(currentOnly: true),
          ),
          choice(
            'search-all',
            s.searchLibrary,
            Symbols.library_music_rounded,
            !local,
            () => browser.filterSearch(currentOnly: false),
          ),
        ],
      ],
      builder: (context, menu, _) => SizedBox.square(
        dimension: 40,
        child: IconButton(
          key: const ValueKey('library-search-menu'),
          tooltip: s.scopedResults(
            selected,
            local ? groupName(s, scope!) : s.searchLibrary,
          ),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          icon: const Icon(Symbols.arrow_drop_down_rounded),
        ),
      ),
    );
  }
}
