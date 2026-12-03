import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/playback_controller.dart';
import 'playback_bar.dart';
import 'track_artwork.dart';

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    required this.controller,
    required this.onBack,
    required this.backFocus,
    super.key,
  });
  final PlaybackController controller;
  final VoidCallback onBack;
  final FocusNode backFocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.snapshot;
      final track = state.track;
      final strings = AppLocalizations.of(context);
      return Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('now-playing-back'),
                    focusNode: backFocus,
                    tooltip: strings.backToLibrary,
                    onPressed: onBack,
                    icon: const Icon(Symbols.arrow_back_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      strings.nowPlaying,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide =
                      constraints.maxWidth >= 900 &&
                      MediaQuery.textScalerOf(context).scale(14) < 22;
                  final artSize = wide
                      ? (constraints.maxHeight - 48).clamp(180.0, 400.0)
                      : (constraints.maxWidth - 64).clamp(120.0, 280.0);
                  final info = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: wide
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      SelectableText(
                        track?.title ?? strings.chooseTrack,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        track?.artist ?? strings.unknownArtist,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (track?.album case final album?)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            album,
                            textAlign: wide
                                ? TextAlign.start
                                : TextAlign.center,
                          ),
                        ),
                      if (state.duration > Duration.zero)
                        Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: Text(
                            playbackTime(state.duration),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                    ],
                  );
                  return SingleChildScrollView(
                    key: const ValueKey('now-playing-scroll'),
                    padding: const EdgeInsets.all(24),
                    child: wide
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TrackArtwork(
                                path: track?.artworkPath,
                                size: artSize,
                              ),
                              const SizedBox(width: 48),
                              Expanded(child: info),
                            ],
                          )
                        : Column(
                            children: [
                              TrackArtwork(
                                path: track?.artworkPath,
                                size: artSize,
                              ),
                              const SizedBox(height: 24),
                              info,
                            ],
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
