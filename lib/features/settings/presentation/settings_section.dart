import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';

class SettingsSection extends StatelessWidget {
  const SettingsSection({this.title, required this.children, super.key});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const outer = Radius.circular(23);
    const inner = Radius.circular(7);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final heading?)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10),
            child: Text(
              heading,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        for (final (index, child) in children.indexed) ...[
          if (index != 0) const SizedBox(height: 3),
          Card.filled(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: index == 0 ? outer : inner,
                bottom: index == children.length - 1 ? outer : inner,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ],
      ],
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.stackBelow = 396,
    super.key,
  });

  final IconData icon;
  final String title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final double stackBelow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildRow);

  Widget _buildRow(BuildContext context, BoxConstraints constraints) {
    final theme = Theme.of(context);
    final width = constraints.maxWidth;
    final narrow = width < 510;
    final stacked =
        trailing != null &&
        onTap == null &&
        width < MediaQuery.textScalerOf(context).scale(stackBelow);
    final detail = subtitle == null
        ? null
        : DefaultTextStyle.merge(
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: narrow ? 12 : 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            child: subtitle!,
          );
    return ListTile(
      contentPadding: EdgeInsets.symmetric(
        horizontal: narrow ? 13 : 19,
        vertical: 5,
      ),
      minTileHeight: narrow ? 58 : 65,
      minLeadingWidth: 24,
      horizontalTitleGap: narrow ? 9 : 14,
      leading: width < 400
          ? null
          : Icon(icon, color: theme.colorScheme.primary),
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontSize: narrow ? 14 : 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?detail, trailing!],
            )
          : detail,
      trailing: stacked || trailing == null
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * .53),
              child: trailing,
            ),
      enabled: enabled,
      onTap: onTap,
    );
  }
}

class SettingsToggle extends StatelessWidget {
  const SettingsToggle({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SettingsRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: ExcludeFocus(
        child: Switch(value: value, onChanged: onChanged),
      ),
    ),
  );
}

class SettingsInstrument extends StatefulWidget {
  const SettingsInstrument({
    required this.tone,
    required this.title,
    required this.onTap,
    required this.builder,
    this.focusNode,
    this.control,
    this.borderRadius = const BorderRadius.all(Radius.circular(30)),
    super.key,
  });

  final AfterglowTone tone;
  final String title;
  final VoidCallback? onTap;
  final Widget Function(bool hovering) builder;
  final FocusNode? focusNode;
  final Widget? control;
  final BorderRadius borderRadius;

  @override
  State<SettingsInstrument> createState() => _SettingsInstrumentState();
}

class _SettingsInstrumentState extends State<SettingsInstrument> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final tone = widget.tone;
    final theme = Theme.of(context);
    final ink = enabled ? tone.ink : theme.colorScheme.onSurfaceVariant;
    final surface = enabled
        ? tone.surface(context)
        : theme.colorScheme.surfaceContainer;
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final duration = reduced ? Duration.zero : Durations.medium2;
    return Semantics(
      button: widget.control == null,
      enabled: enabled,
      child: MergeSemantics(
        child: Material(
          color: surface,
          borderRadius: _hovered && enabled
              ? BorderRadius.circular(35)
              : widget.borderRadius,
          animationDuration: duration,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            focusNode: widget.focusNode,
            onHover: (hovered) => setState(() => _hovered = hovered),
            hoverColor: ink.withValues(alpha: .08),
            focusColor: ink.withValues(alpha: .18),
            splashColor: ink.withValues(alpha: .12),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final small = bounds.maxWidth < 200;
                final compact = bounds.maxWidth < 260;
                final side = small
                    ? 10.0
                    : compact
                    ? 13.0
                    : 18.0;
                return Padding(
                  padding: EdgeInsets.fromLTRB(side, side - 2, side, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Row(
                          spacing: small ? 2 : 8,
                          children: [
                            Expanded(
                              child: Text(
                                widget.title,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: small
                                      ? 16
                                      : compact
                                      ? 19
                                      : 22,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                            if (widget.control case final control?)
                              ExcludeFocus(child: control)
                            else if (enabled)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: ink,
                                ),
                                child: Padding(
                                  padding: EdgeInsets.all(small ? 5 : 7),
                                  child: AnimatedRotation(
                                    turns: _hovered ? .03 : 0,
                                    duration: duration,
                                    curve: Easing.emphasizedDecelerate,
                                    child: Icon(
                                      Symbols.north_east_rounded,
                                      size: small ? 17 : 20,
                                      weight: 500,
                                      color: surface,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      DefaultTextStyle(
                        style: theme.textTheme.labelLarge!.copyWith(
                          color: ink,
                          fontSize: small ? 12 : 14,
                        ),
                        child: widget.builder(_hovered && enabled && !reduced),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
