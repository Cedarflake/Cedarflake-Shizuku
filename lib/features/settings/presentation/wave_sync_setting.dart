import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/application/timing/wave_sync_controller.dart';
import 'settings_section.dart';
import 'wave_sync_dialog.dart';

class WaveSyncSetting extends StatelessWidget {
  const WaveSyncSetting({
    required this.sync,
    required this.showDeviceName,
    super.key,
  });

  final WaveSyncController sync;
  final bool showDeviceName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppLocalizations.of(context);
    final device = sync.output;
    return SettingsInstrument(
      key: const ValueKey('open-wave-sync'),
      tone: AfterglowTone.citrus,
      title: strings.waveSync,
      onTap: device == null ? null : () => showWaveSyncDialog(context, sync),
      builder: (_) {
        if (device == null) return Text(strings.waveNoOutput);
        final measurement = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.waveMilliseconds(sync.delayMs),
              semanticsLabel: sync.delayMs == 0
                  ? strings.waveNoDelay
                  : strings.waveDelay(sync.delayMs),
              style: theme.textTheme.headlineLarge?.copyWith(
                color: AfterglowTone.citrus.ink,
                fontSize: 38,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              showDeviceName ? device.name : strings.waveSyncByDevice,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );
        final trace = CustomPaint(
          painter: _SyncTrace(sync.delayMs),
          size: const Size(406, 188),
        );
        return LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth < MediaQuery.textScalerOf(context).scale(355)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  measurement,
                  SizedBox(height: 88, child: FittedBox(child: trace)),
                ],
              );
            }
            return Row(
              children: [
                Expanded(flex: 2, child: measurement),
                Expanded(
                  flex: 3,
                  child: SizedBox(height: 138, child: FittedBox(child: trace)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SyncTrace extends CustomPainter {
  const _SyncTrace(this.delayMs);
  final int delayMs;

  @override
  void paint(Canvas canvas, Size size) {
    const tone = AfterglowTone.citrus;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = tone.ink.withValues(alpha: .4);
    for (final x in [97.0, 203.0, 309.0]) {
      final extent = x == 203 ? 84.0 : 43.0;
      for (var y = 94 - extent; y < 94 + extent; y += 8) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
      }
    }
    for (var i = 0; i < 2; i++) {
      final line = Path()..moveTo(0, 94);
      for (var k = 1; k <= 134; k++) {
        final wave =
            math.sin(k * .235 + i * delayMs / 130) * math.sin(k * .0234);
        line.lineTo(k * 3.0, 94 + wave * 55);
      }
      canvas.drawPath(
        line,
        paint
          ..strokeWidth = i == 0 ? 12 : 6
          ..color = i == 0 ? tone.ink : tone.accent,
      );
    }
    const center = Offset(201, 94);
    canvas.drawCircle(
      center,
      14,
      paint
        ..style = PaintingStyle.fill
        ..color = tone.ink,
    );
    canvas.drawCircle(center, 10, paint..color = const Color(0xfffdfeda));
  }

  @override
  bool shouldRepaint(_SyncTrace oldDelegate) => delayMs != oldDelegate.delayMs;
}
