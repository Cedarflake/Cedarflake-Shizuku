import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../app/presentation/supporting_layout.dart';
import '../../../app/window/window_app_bar.dart';
import '../application/listening_controller.dart';
import '../application/playback_controller.dart';
import '../domain/playback_state.dart';
import 'playback_lyrics.dart';
import 'track_artwork.dart';
import 'now_playing_route.dart';

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    required this.controller,
    required this.onBack,
    required this.backFocus,
    this.listening,
    this.nativeRegions = true,
    this.supportingPanel,
    this.artworkHeroTag,
    super.key,
  });
  final PlaybackController controller;
  final ListeningController? listening;
  final VoidCallback onBack;
  final FocusNode backFocus;
  final bool nativeRegions;
  final Widget? supportingPanel;
  final Object? artworkHeroTag;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, listening]),
    builder: (context, _) {
      final state = controller.snapshot;
      final track = state.track;
      final details = listening?.details;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      Widget artwork(double size) {
        final cover = TrackArtwork(
          path: track?.artworkPath,
          bytes: details?.artwork,
          size: size,
        );
        return artworkHeroTag == null
            ? cover
            : Hero(
                tag: artworkHeroTag!,
                curve: nowPlayingMotionCurve,
                reverseCurve: nowPlayingMotionCurve,
                flightShuttleBuilder: TrackArtwork.buildHeroFlight,
                child: cover,
              );
      }

      final title = details?.title ?? track?.title ?? strings.nothingPlaying;
      final artist = details?.artist ?? track?.artist ?? strings.unknownArtist;
      final album = details?.album ?? track?.album;
      final titleStyle = text.headlineMedium!.copyWith(
        fontWeight: FontWeight.w500,
      );
      final artistStyle = text.titleMedium!.copyWith(
        color: colors.onSurfaceVariant,
      );
      final albumStyle = text.bodyMedium!.copyWith(
        color: colors.onSurfaceVariant,
      );
      double textHeight(
        String value,
        TextStyle style,
        double width,
        int lines,
      ) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: lines,
        );
        try {
          painter.layout(maxWidth: width);
          return painter.height;
        } finally {
          painter.dispose();
        }
      }

      ({Widget child, double coverHeight}) record(
        double maximumCoverSize,
        BoxConstraints constraints,
      ) {
        final width = math.min(400.0, constraints.maxWidth);
        final detailsHeight =
            textHeight(title, titleStyle, width, 2) +
            8 +
            textHeight(artist, artistStyle, width, 1) +
            (album == null ? 0 : 6 + textHeight(album, albumStyle, width, 1));
        final gap = constraints.maxHeight < 280 ? 12.0 : 24.0;
        final coverSize = math.min(
          math.min(maximumCoverSize, width),
          math.max(48.0, constraints.maxHeight - detailsHeight - gap),
        );
        final contentHeight = coverSize + gap + detailsHeight;
        final scale = math.min(1.0, constraints.maxHeight / contentHeight);
        return (
          coverHeight: coverSize * scale,
          child: Align(
            alignment: Alignment.topCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    artwork(coverSize),
                    SizedBox(height: gap),
                    SelectableText(
                      title,
                      minLines: 1,
                      maxLines: 2,
                      scrollPhysics: const NeverScrollableScrollPhysics(),
                      style: titleStyle,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: artistStyle,
                    ),
                    if (album != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          album,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: albumStyle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      Widget lyrics({double? lineAnchorY}) => PlaybackLyrics(
        trackKey: track?.path ?? '',
        text: details?.lyrics,
        position: state.position,
        playing: state.phase == PlaybackPhase.playing,
        canSeek: state.canSeek,
        pendingSeek: state.pendingSeek,
        offset: listening?.offset ?? Duration.zero,
        loading: listening?.loading ?? false,
        unavailable: details?.lyricsUnavailable ?? false,
        offsetSaveFailed: listening?.offsetSaveFailed ?? false,
        lineAnchorY: lineAnchorY,
        onSeek: controller.seek,
        onOffsetChanged: (offset) {
          if (controller.snapshot.track?.path == track?.path) {
            listening?.setOffset(offset);
          }
        },
        onRetry: () => listening?.retry(),
      );
      return Material(
        color: colors.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-.65, -.25),
              radius: 1.1,
              colors: [
                colors.secondaryContainer.withValues(alpha: .35),
                colors.surface.withValues(alpha: 0),
              ],
            ),
          ),
          child: Column(
            children: [
              WindowAppBar(
                nativeRegions: nativeRegions,
                backgroundColor: Colors.transparent,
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
                        final scale = MediaQuery.textScalerOf(context)
                            .scale(14);
                        final wide = constraints.maxWidth >= 600 && scale < 22;
                        final compact = constraints.maxWidth < 800;
                        if (wide) {
                          final gap = compact ? 28.0 : 52.0;
                          final inset = compact ? 20.0 : 36.0;

                          return Padding(
                            padding: EdgeInsets.fromLTRB(inset, 12, inset, 28),
                            child: LayoutBuilder(
                              builder: (context, bodyConstraints) {
                                final cover = record(
                                  400,
                                  BoxConstraints(
                                    maxWidth:
                                        (bodyConstraints.maxWidth - gap) / 2,
                                    maxHeight: math.max(
                                      0,
                                      bodyConstraints.maxHeight - 32,
                                    ),
                                  ),
                                );
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                        ),
                                        child: cover.child,
                                      ),
                                    ),
                                    SizedBox(width: gap),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: SizedBox(
                                          height: math.max(
                                            0,
                                            math.min(
                                              bodyConstraints.maxHeight - 16,
                                              compact ? 360 : 420,
                                            ),
                                          ),
                                          child: lyrics(
                                            lineAnchorY: cover.coverHeight / 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          );
                        }
                        return Column(
                          children: [
                            SizedBox(
                              height: constraints.maxHeight * .46,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: LayoutBuilder(
                                  builder: (context, recordConstraints) =>
                                      record(140, recordConstraints).child,
                                ),
                              ),
                            ),
                            Expanded(child: lyrics()),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
