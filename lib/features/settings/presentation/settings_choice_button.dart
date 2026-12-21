import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

class SettingsChoiceButton<T> extends StatefulWidget {
  const SettingsChoiceButton({
    required this.buttonKey,
    required this.label,
    required this.value,
    required this.labels,
    required this.onSelected,
    super.key,
  });

  final Key buttonKey;
  final String label;
  final T value;
  final Map<T, String> labels;
  final ValueChanged<T> onSelected;

  @override
  State<SettingsChoiceButton<T>> createState() =>
      _SettingsChoiceButtonState<T>();
}

class _SettingsChoiceButtonState<T> extends State<SettingsChoiceButton<T>> {
  static const _itemPadding = EdgeInsetsDirectional.fromSTEB(12, 0, 16, 0);
  static const _markerWidth = 8.0;
  static const _iconGap = 12.0;
  static const _minWidth = 112.0;
  static const _maxWidth = 280.0;

  final _buttonFocus = FocusNode();
  bool _open = false;

  // Keep the menu's native reading direction so its scrollbar stays at the end.
  double _menuWidth(BuildContext context) {
    if (!_open) return _minWidth;
    final label = Theme.of(context).textTheme.labelLarge!;
    final style = MediaQuery.boldTextOf(context)
        ? label.copyWith(fontWeight: FontWeight.bold)
        : label;
    // One unwrapped paragraph measures the longest label at the current scale.
    final width = TextPainter.computeWidth(
      text: TextSpan(text: widget.labels.values.join('\n'), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final inset = _itemPadding.horizontal + _markerWidth + _iconGap;
    return (width.ceilToDouble() + inset).clamp(_minWidth, _maxWidth);
  }

  @override
  void dispose() {
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = _menuWidth(context);
    return MenuAnchor(
      animated:
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.reduceMotionOf(context),
      crossAxisUnconstrained: false,
      alignmentOffset: Offset(-width, 0),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomEnd,
        visualDensity: VisualDensity.standard,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 8),
        ),
        minimumSize: WidgetStatePropertyAll(Size(width, 0)),
        maximumSize: WidgetStatePropertyAll(
          Size(
            width,
            (MediaQuery.sizeOf(context).height * .45).clamp(0.0, 336.0),
          ),
        ),
      ),
      childFocusNode: _buttonFocus,
      semanticLabel: widget.label,
      onOpen: () => setState(() => _open = true),
      onClose: () => setState(() => _open = false),
      menuChildren: [
        for (final entry in widget.labels.entries)
          Semantics(
            checked: entry.key == widget.value,
            inMutuallyExclusiveGroup: true,
            child: MenuItemButton(
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(_itemPadding),
                minimumSize: WidgetStatePropertyAll(Size(_minWidth, 40)),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => widget.onSelected(entry.key),
              leadingIcon: SizedBox(
                width: _markerWidth,
                child: entry.key == widget.value
                    ? const Icon(Symbols.circle_rounded, size: 6, fill: 1)
                    : null,
              ),
              child: Text(entry.value),
            ),
          ),
      ],
      builder: (context, menu, child) => Semantics(
        label: widget.label,
        child: TextButton.icon(
          key: widget.buttonKey,
          style: TextButton.styleFrom(
            maximumSize: const Size(_maxWidth, double.infinity),
          ),
          focusNode: _buttonFocus,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          iconAlignment: IconAlignment.end,
          icon: Icon(
            _open ? Symbols.expand_less_rounded : Symbols.expand_more_rounded,
          ),
          label: Text(
            widget.labels[widget.value]!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
