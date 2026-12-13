import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';

class LibrarySearchBar extends StatelessWidget {
  const LibrarySearchBar({required this.controller, super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    void clear() {
      controller.clear();
    }

    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 345;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (box.maxWidth - 36).clamp(0.0, 600.0),
          ),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => CallbackShortcuts(
              bindings: {
                if (controller.text.isNotEmpty &&
                    controller.value.composing.isCollapsed)
                  const SingleActivator(LogicalKeyboardKey.escape): clear,
              },
              child: SearchBar(
                key: const ValueKey('library-search'),
                controller: controller,
                constraints: const BoxConstraints(minHeight: 44, maxHeight: 44),
                elevation: const WidgetStatePropertyAll(0),
                padding: const WidgetStatePropertyAll(
                  EdgeInsetsDirectional.only(start: 16, end: 4),
                ),
                leading: const Icon(Symbols.search_rounded),
                hintText: narrow ? strings.shortSearch : strings.librarySearch,
                trailing: controller.text.isEmpty
                    ? null
                    : [
                        IconButton(
                          tooltip: strings.clearSearch,
                          icon: const Icon(Symbols.close_rounded),
                          onPressed: clear,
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
