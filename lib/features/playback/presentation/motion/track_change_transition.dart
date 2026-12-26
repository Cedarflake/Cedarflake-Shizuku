import 'package:material_ui/material_ui.dart';

class TrackChangeTransition extends StatelessWidget {
  const TrackChangeTransition({
    required this.identity,
    required this.child,
    this.overlay = false,
    super.key,
  });

  final Object? identity;
  final Widget child;
  final bool overlay;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration:
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300),
    switchInCurve: Curves.easeInOut,
    switchOutCurve: overlay ? const Threshold(0) : Curves.easeInOut,
    layoutBuilder: (current, previous) => Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        for (final outgoing in previous)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: overlay
                      ? outgoing
                      : OverflowBox(
                          alignment: AlignmentDirectional.topStart,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: outgoing,
                        ),
                ),
              ),
            ),
          ),
        ?current,
      ],
    ),
    child: KeyedSubtree(key: ValueKey(identity), child: child),
  );
}
