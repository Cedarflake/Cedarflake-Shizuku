import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../motion/browse_motion.dart';

/// A single copy of each pane moves between its column and compact tab.
class HomeSections extends StatelessWidget {
  const HomeSections({
    required this.paired,
    this.selectionBar,
    required this.showAdded,
    required this.onTab,
    required this.recent,
    required this.gallery,
    required this.more,
    super.key,
  });

  final bool paired;
  final Widget? selectionBar;
  final bool showAdded;
  final ValueChanged<bool> onTab;
  final Widget recent;
  final Widget Function(double split) gallery;
  final Widget Function(bool) more;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final reduced = reduceBrowseMotion(context);
    final time = reduced ? Duration.zero : Durations.medium2;
    final headings = Row(
      children: [
        Expanded(
          flex: 58,
          child: selectionBar ?? _heading(context, s.recentPlayed, false),
        ),
        const SizedBox(width: 4),
        Expanded(flex: 42, child: _heading(context, s.recentAdded, true)),
      ],
    );
    final tabs =
        selectionBar ??
        DefaultTabController(
          key: ValueKey(reduced),
          length: 2,
          animationDuration: time,
          initialIndex: showAdded ? 1 : 0,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TabBar(
                      tabAlignment: TabAlignment.start,
                      isScrollable: true,
                      dividerHeight: 0,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                      splashBorderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                      tabs: [
                        Tab(text: s.recentPlayed),
                        Tab(text: s.recentAdded),
                      ],
                      onTap: (index) => onTab(index == 1),
                    ),
                  ),
                  more(showAdded),
                  const SizedBox(width: 16),
                ],
              ),
              const Divider(height: 1, endIndent: 16),
            ],
          ),
        );

    Widget header(Widget child, double offset, bool active) =>
        FractionalTranslation(
          key: ValueKey(child == tabs),
          translation: Offset(0, offset),
          child: _interactive(child, active),
        );

    // One tween keeps both panes on the same path when the user reverses
    // direction or switches tabs during a resize.
    Widget sections(Offset position) {
      final split = position.dx;
      final slide = position.dy;
      final albums = gallery(split);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 57,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (split > 0) header(headings, split - 1, paired),
                  if (split < 1) header(tabs, split, !paired),
                ],
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                final column = (width - 4) * .58;
                final left = -width * slide;
                final recentWidth = width + (column - width) * split;
                final albumWidth = width - (column + 4) * split;
                return ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (slide < 1)
                        PositionedDirectional(
                          key: const ValueKey('recent-pane'),
                          start: left,
                          width: recentWidth,
                          top: 0,
                          bottom: 0,
                          child: _interactive(recent, paired || !showAdded),
                        ),
                      PositionedDirectional(
                        key: const ValueKey('album-pane'),
                        start: left + recentWidth + 4 * split,
                        width: albumWidth,
                        top: 0,
                        bottom: 0,
                        child: Visibility(
                          visible: split > 0 || slide > 0,
                          maintainState: true,
                          child: _interactive(albums, paired || showAdded),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    final target = paired
        ? const Offset(1, 0)
        : showAdded
        ? const Offset(0, 1)
        : Offset.zero;
    if (reduced) return sections(target);
    return TweenAnimationBuilder<Offset>(
      tween: Tween(end: target),
      duration: time,
      curve: Easing.standard,
      builder: (context, value, _) => sections(value),
    );
  }

  Widget _heading(BuildContext context, String label, bool added) => Row(
    children: [
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
      more(added),
      const SizedBox(width: 16),
    ],
  );

  Widget _interactive(Widget child, bool active) => IgnorePointer(
    ignoring: !active,
    child: ExcludeFocus(
      excluding: !active,
      child: ExcludeSemantics(
        excluding: !active,
        child: HeroMode(enabled: active, child: child),
      ),
    ),
  );
}
