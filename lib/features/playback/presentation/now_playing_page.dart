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
import 'track_change_transition.dart';
import 'now_playing_route.dart';

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({
    required this.controller,
    required this.onBack,
    required this.backFocus,
    this.listening,
    this.nativeRegions = true,
    this.supportingPanel,
    this.onCloseQueue,
    this.artworkHeroTag,
    super.key,
  });
  final PlaybackController controller;
  final ListeningController? listening;
  final VoidCallback onBack;
  final FocusNode backFocus;
  final bool nativeRegions;
  final Widget? supportingPanel;
  final VoidCallback? onCloseQueue;
  final Object? artworkHeroTag;

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  static const _maximumArtworkSize = 520.0;
  // Keep the offset dialog and scroll state when the cover layout changes.
  final _lyricsKey = GlobalKey();
  PlaybackTrack? _track;

  @override
  void initState() {
    super.initState();
    _track = widget.controller.snapshot.track;
    widget.controller.addListener(_updateTrack);
  }

  @override
  void didUpdateWidget(NowPlayingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_updateTrack);
      _track = widget.controller.snapshot.track;
      widget.controller.addListener(_updateTrack);
    }
  }

  void _updateTrack() {
    final track = widget.controller.snapshot.track;
    if (!identical(track, _track)) setState(() => _track = track);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_updateTrack);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.listening]),
    builder: (context, _) {
      final controller = widget.controller;
      final listening = widget.listening;
      final track = _track;
      final details = listening?.details;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      Widget artwork(double size) {
        final cover = TrackArtwork(
          path: track?.artworkPath,
          bytes: details?.artwork,
          loading: listening?.loading ?? false,
          size: size,
          decodeSize: _maximumArtworkSize,
        );
        return widget.artworkHeroTag == null
            ? cover
            : Hero(
                tag: widget.artworkHeroTag!,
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
      final information = TrackChangeTransition(
        identity: (title, artist, album),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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

      ({Widget child, double coverHeight, double topInset}) record(
        double maximumCoverSize,
        BoxConstraints constraints,
        double detailsHeight,
        Widget information,
      ) {
        final width = math.min(maximumCoverSize, constraints.maxWidth);
        final gap = constraints.maxHeight < 280 ? 12.0 : 24.0;
        final coverSize = math.min(
          math.min(maximumCoverSize, width),
          math.max(48.0, constraints.maxHeight - detailsHeight - gap),
        );
        final contentHeight = coverSize + gap + detailsHeight;
        final scale = math.min(1.0, constraints.maxHeight / contentHeight);
        return (
          coverHeight: coverSize * scale,
          topInset: math.max(
            0,
            (constraints.maxHeight - contentHeight * scale) / 2,
          ),
          child: Align(
            alignment: Alignment.center,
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
                    SizedBox(
                      width: width,
                      height: detailsHeight,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: AlignmentDirectional.topStart,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: information,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      Widget lyrics({double? lineAnchorY}) => ListenableBuilder(
        key: _lyricsKey,
        listenable: controller,
        builder: (context, _) {
          final state = controller.snapshot;
          return PlaybackLyrics(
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
        },
      );
      Widget compactLayout(double recordHeight, double gap) {
        final size = math.min(116.0, recordHeight);
        return Column(
          children: [
            SizedBox(
              height: size,
              child: Row(
                children: [
                  artwork(size),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TrackChangeTransition(
                      identity: (title, artist, album),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: text.titleLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Flexible(
                            child: Text(
                              [artist, ?album].join(' · '),
                              style: albumStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: gap),
            Expanded(child: lyrics()),
          ],
        );
      }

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
                nativeRegions: widget.nativeRegions,
                backgroundColor: Colors.transparent,
                title: Text(strings.nowPlaying),
                leading: IconButton(
                  key: const ValueKey('now-playing-back'),
                  focusNode: widget.backFocus,
                  tooltip: strings.backToLibrary,
                  onPressed: widget.onBack,
                  icon: const Icon(Symbols.arrow_back_rounded),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1600),
                      child: SupportingLayout(
                        panel: widget.supportingPanel,
                        minimumContentWidth: 800,
                        onDismissOverlay: widget.onCloseQueue,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final textScale = MediaQuery.textScalerOf(context)
                                .scale(14);
                            final wide =
                                constraints.maxWidth >= 600 && textScale < 22;
                            final inset = wide
                                ? (constraints.maxWidth * .025).clamp(
                                    16.0,
                                    40.0,
                                  )
                                : 12.0;
                            return Padding(
                              padding: EdgeInsets.symmetric(horizontal: inset),
                              child: LayoutBuilder(
                                builder: (context, body) {
                                  final gap = wide
                                      ? (body.maxWidth * .045).clamp(24.0, 56.0)
                                      : 16.0;
                                  final recordHeight = wide
                                      ? body.maxHeight
                                      : (body.maxHeight - gap) * .42;
                                  final maximumCoverSize = wide
                                      ? math.min(
                                          _maximumArtworkSize,
                                          body.maxHeight * .6,
                                        )
                                      : 240.0;
                                  final recordConstraints = BoxConstraints(
                                    maxWidth: wide
                                        ? (body.maxWidth - gap) / 2
                                        : body.maxWidth,
                                    maxHeight: recordHeight,
                                  );
                                  final informationWidth = math.min(
                                    maximumCoverSize,
                                    recordConstraints.maxWidth,
                                  );
                                  final detailsHeight =
                                      textHeight(
                                        title,
                                        titleStyle,
                                        informationWidth,
                                        2,
                                      ) +
                                      8 +
                                      textHeight(
                                        artist,
                                        artistStyle,
                                        informationWidth,
                                        1,
                                      ) +
                                      (album == null
                                          ? 0
                                          : 6 +
                                                textHeight(
                                                  album,
                                                  albumStyle,
                                                  informationWidth,
                                                  1,
                                                ));
                                  if (!wide &&
                                      recordHeight < detailsHeight + 120) {
                                    return compactLayout(recordHeight, gap);
                                  }
                                  final reduceMotion =
                                      MediaQuery.disableAnimationsOf(context) ||
                                      MediaQuery.reduceMotionOf(context);
                                  return TweenAnimationBuilder<double>(
                                    tween: Tween(end: detailsHeight),
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 300),
                                    curve: nowPlayingMotionCurve,
                                    child: information,
                                    builder: (context, height, child) {
                                      final cover = record(
                                        maximumCoverSize,
                                        recordConstraints,
                                        reduceMotion ? detailsHeight : height,
                                        child!,
                                      );
                                      return Flex(
                                        direction: wide
                                            ? Axis.horizontal
                                            : Axis.vertical,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            flex: wide ? 1 : 42,
                                            child: cover.child,
                                          ),
                                          SizedBox(
                                            width: wide ? gap : 0,
                                            height: wide ? 0 : gap,
                                          ),
                                          Expanded(
                                            flex: wide ? 1 : 58,
                                            child: lyrics(
                                              lineAnchorY: wide
                                                  ? cover.topInset +
                                                        cover.coverHeight / 2
                                                  : null,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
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
