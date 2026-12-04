import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../app/presentation/supporting_layout.dart';
import '../../../app/window/window_app_bar.dart';
import '../application/playback_controller.dart';
import 'playback_progress.dart';
import 'track_artwork.dart';

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    required this.controller,
    required this.onBack,
    required this.backFocus,
    this.nativeRegions = true,
    this.supportingPanel,
    super.key,
  });
  final PlaybackController controller;
  final VoidCallback onBack;
  final FocusNode backFocus;
  final bool nativeRegions;
  final Widget? supportingPanel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.snapshot;
      final track = state.track;
      final strings = AppLocalizations.of(context);
      return Material(
        color: Theme.of(context).colorScheme.surfaceBright,
        child: Column(
          children: [
            WindowAppBar(
              nativeRegions: nativeRegions,
              title: Text(strings.nowPlaying),
              leading: IconButton(
                key: const ValueKey('now-playing-back'),
                focusNode: backFocus,
                tooltip: strings.backToLibrary,
                onPressed: onBack,
                icon: const Icon(Symbols.arrow_back_rounded),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: SupportingLayout(
                  panel: supportingPanel,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide =
                          constraints.maxWidth >= 900 &&
                          MediaQuery.textScalerOf(context).scale(14) < 22;
                      final artSize = (constraints.maxWidth - 48).clamp(
                        0.0,
                        wide ? 360.0 : 300.0,
                      );
                      final textTheme = Theme.of(context).textTheme;
                      final secondaryColor = Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant;
                      return SingleChildScrollView(
                        key: const ValueKey('now-playing-scroll'),
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: SizedBox(
                            width: artSize,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TrackArtwork(
                                  path: track?.artworkPath,
                                  size: artSize,
                                ),
                                const SizedBox(height: 24),
                                SelectableText(
                                  track?.title ?? strings.chooseTrack,
                                  style: textTheme.headlineMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  track?.artist ?? strings.unknownArtist,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: secondaryColor,
                                  ),
                                ),
                                if (track?.album case final album?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      album,
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: secondaryColor,
                                      ),
                                    ),
                                  ),
                                if (state.duration > Duration.zero)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: Text(
                                      playbackTime(state.duration),
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: secondaryColor,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
