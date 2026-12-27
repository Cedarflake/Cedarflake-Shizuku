import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';
import '../../../app/presentation/shizuku_icon.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';

enum SettingsCategory {
  audio(Symbols.graphic_eq_rounded, AfterglowTone.sea),
  appearance(Symbols.palette_rounded, AfterglowTone.berry),
  sync(Symbols.headphones_rounded, AfterglowTone.citrus),
  window(Symbols.keyboard_rounded, AfterglowTone.melon);

  const SettingsCategory(this.icon, this.tone);
  final IconData icon;
  final AfterglowTone tone;

  MaterialShapeBorder get badge => MaterialShapeBorder(
    shape: switch (this) {
      audio => MaterialShapes.cookie9Sided,
      appearance => MaterialShapes.flower,
      sync => MaterialShapes.clover8Leaf,
      window => MaterialShapes.cookie4Sided,
    },
  );
}

typedef SettingsLabels = ({String title, String short});

class SettingsNavigation extends StatelessWidget {
  const SettingsNavigation({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.compact,
    required this.dense,
    super.key,
  });

  final Map<SettingsCategory, SettingsLabels> categories;
  final SettingsCategory selected;
  final ValueChanged<SettingsCategory> onSelected;
  final bool compact;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final buttons = [
      for (final (i, entry) in categories.entries.indexed)
        _CategoryButton(
          key: ValueKey('settings-${entry.key.name}'),
          category: entry.key,
          labels: entry.value,
          selected: selected == entry.key,
          first: i == 0,
          last: i == categories.length - 1,
          compact: compact,
          dense: dense,
          onPressed: () => onSelected(entry.key),
        ),
    ];
    final navigation = compact
        ? Row(
            spacing: 4,
            children: [for (final button in buttons) Expanded(child: button)],
          )
        : LayoutBuilder(
            builder: (context, bounds) => ScrollConfiguration(
              behavior: const ShizukuScrollBehavior(showScrollbars: false),
              child: SingleChildScrollView(
                primary: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 4,
                        children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              10,
                              0,
                              0,
                              16,
                            ),
                            child: Text(
                              s.settings,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          ...buttons,
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          24,
                          0,
                          4,
                        ),
                        child: Row(
                          spacing: 9,
                          children: [
                            const ShizukuIcon(size: 22),
                            Flexible(
                              child: Text(
                                s.appName,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: s.settingsCategories,
      child: navigation,
    );
  }
}

class _CategoryButton extends StatefulWidget {
  const _CategoryButton({
    required this.category,
    required this.labels,
    required this.selected,
    required this.first,
    required this.last,
    required this.compact,
    required this.dense,
    required this.onPressed,
    super.key,
  });

  final SettingsCategory category;
  final SettingsLabels labels;
  final bool selected;
  final bool first;
  final bool last;
  final bool compact;
  final bool dense;
  final VoidCallback onPressed;

  @override
  State<_CategoryButton> createState() => _CategoryButtonState();
}

class _CategoryButtonState extends State<_CategoryButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final category = widget.category;
    final selected = widget.selected;
    final compact = widget.compact;
    final dense = widget.dense;
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final start = Radius.circular(widget.first ? 27 : 12);
    final end = Radius.circular(widget.last ? 27 : 12);
    final radius = selected
        ? BorderRadius.circular(38)
        : compact
        ? BorderRadius.horizontal(left: start, right: end)
        : BorderRadius.vertical(top: start, bottom: end);
    final size = dense ? (selected ? 41.0 : 37.0) : (selected ? 52.0 : 44.0);
    final icon = Icon(
      category.icon,
      color: compact ? null : category.tone.ink,
      size: compact ? 19 : 22,
      weight: 430,
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Tooltip(
        message: widget.labels.title,
        excludeFromSemantics: true,
        child: FilledButton(
          onPressed: widget.onPressed,
          onHover: compact ? null : (value) => setState(() => _hovered = value),
          style: FilledButton.styleFrom(
            backgroundColor: selected
                ? (compact ? colors.primary : colors.primaryContainer)
                : colors.surfaceContainerLow,
            foregroundColor: selected
                ? (compact ? colors.onPrimary : colors.onPrimaryContainer)
                : colors.onSurface,
            padding: EdgeInsets.symmetric(
              horizontal: compact
                  ? 2
                  : dense
                  ? 8
                  : 13,
              vertical: compact ? 4 : 8,
            ),
            minimumSize: Size(
              0,
              compact
                  ? 44
                  : selected
                  ? 87
                  : 73,
            ),
            shape: RoundedRectangleBorder(borderRadius: radius),
            animationDuration: reduced ? Duration.zero : Durations.medium1,
            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: dense ? 14 : 15,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final label = compact ? widget.labels.short : widget.labels.title;
              final iconsOnly =
                  compact &&
                  bounds.maxWidth < MediaQuery.textScalerOf(context).scale(75);
              if (iconsOnly) {
                return Semantics(label: widget.labels.title, child: icon);
              }
              return Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                spacing: compact
                    ? 5
                    : dense
                    ? 7
                    : 12,
                children: [
                  if (compact)
                    icon
                  else
                    SizedBox.square(
                      dimension: size,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: AnimatedRotation(
                              turns: _hovered ? .09 : 0,
                              duration: reduced
                                  ? Duration.zero
                                  : Durations.long1,
                              curve: Easing.emphasizedDecelerate,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: category.badge,
                                  color: category.tone.surface(context),
                                ),
                              ),
                            ),
                          ),
                          icon,
                        ],
                      ),
                    ),
                  Flexible(
                    child: Text(
                      label,
                      semanticsLabel: widget.labels.title,
                      textAlign: compact ? TextAlign.center : TextAlign.start,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
