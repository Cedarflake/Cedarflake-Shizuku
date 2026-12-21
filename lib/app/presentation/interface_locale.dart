import 'package:flutter/widgets.dart';

import '../../features/settings/application/appearance_controller.dart';
import '../../features/settings/domain/appearance_preferences.dart';
import '../../l10n/app_localizations.dart';

/// The native tray and app theme need the same language even with the window hidden.
final class InterfaceLocale extends ValueNotifier<Locale>
    with WidgetsBindingObserver {
  InterfaceLocale(this._appearance) : super(_resolve(_appearance.language)) {
    WidgetsBinding.instance.addObserver(this);
    _appearance.addListener(_refresh);
  }

  final AppearanceController _appearance;

  static Locale _resolve(AppLanguage language) {
    if (language != AppLanguage.system) return Locale(language.name);
    return basicLocaleListResolution(
      WidgetsBinding.instance.platformDispatcher.locales,
      AppLocalizations.supportedLocales,
    );
  }

  void _refresh() => value = _resolve(_appearance.language);

  @override
  void didChangeLocales(List<Locale>? locales) => _refresh();

  @override
  void dispose() {
    _appearance.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
