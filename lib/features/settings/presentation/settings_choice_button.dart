import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/trailing_menu_anchor.dart';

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
  final _buttonFocus = FocusNode();
  bool _open = false;

  @override
  void dispose() {
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TrailingMenuAnchor(
      style: MenuStyle(
        visualDensity: VisualDensity.standard,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 8),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(112, 0)),
        maximumSize: WidgetStatePropertyAll(
          Size(
            280,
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
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
                minimumSize: WidgetStatePropertyAll(Size(112, 40)),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                maximumSize: WidgetStatePropertyAll(Size(280, double.infinity)),
              ),
              onPressed: () => widget.onSelected(entry.key),
              leadingIcon: SizedBox(
                width: 8,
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
