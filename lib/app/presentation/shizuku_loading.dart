import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

class ShizukuLoading extends StatefulWidget {
  const ShizukuLoading({super.key});

  @override
  State<ShizukuLoading> createState() => _ShizukuLoadingState();
}

class _ShizukuLoadingState extends State<ShizukuLoading> {
  late final Timer _delay;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(const Duration(milliseconds: 250), () {
      setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Center(
      child: TickerMode(
        enabled:
            !MediaQuery.disableAnimationsOf(context) &&
            !MediaQuery.reduceMotionOf(context),
        child: LoadingIndicator(
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          semanticsLabel: AppLocalizations.of(context).contentLoading,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }
}
