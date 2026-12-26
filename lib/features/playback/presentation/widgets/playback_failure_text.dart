import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/playback_state.dart';

String playbackFailureText(AppLocalizations strings, PlaybackFailure failure) =>
    switch (failure) {
      PlaybackFailure.missingFile ||
      PlaybackFailure.invalidMedia => strings.audioInvalid,
      PlaybackFailure.output => strings.audioOutputFailed,
      PlaybackFailure.unavailable => strings.audioBackendUnavailable,
      PlaybackFailure.operation => strings.audioPlaybackFailed,
    };

Color playbackFailureColor(ColorScheme colors, PlaybackFailure failure) =>
    switch (failure) {
      PlaybackFailure.output || PlaybackFailure.unavailable => colors.error,
      _ => colors.onSurfaceVariant,
    };
