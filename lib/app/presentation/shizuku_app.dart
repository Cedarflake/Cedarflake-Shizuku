import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../features/library/application/library_controller.dart';
import '../../features/library/presentation/library_page.dart';
import '../window/window_controller.dart';
import '../window/window_frame.dart';
import 'shizuku_theme.dart';

class ShizukuApp extends StatelessWidget {
  const ShizukuApp({
    required this.window,
    this.nativeRegions = true,
    this.library,
    this.selectFolder,
    super.key,
  });

  final WindowController window;
  final bool nativeRegions;
  final LibraryController? library;
  final Future<String?> Function()? selectFolder;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (context) => AppLocalizations.of(context).appName,
    locale: const Locale('zh'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: shizukuTheme(Brightness.light),
    darkTheme: shizukuTheme(Brightness.dark),
    home: _ApplicationShell(
      window: window,
      nativeRegions: nativeRegions,
      library: library,
      selectFolder: selectFolder,
    ),
  );
}

class _ApplicationShell extends StatelessWidget {
  const _ApplicationShell({
    required this.window,
    required this.nativeRegions,
    this.library,
    this.selectFolder,
  });
  final WindowController window;
  final bool nativeRegions;
  final LibraryController? library;
  final Future<String?> Function()? selectFolder;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: WindowFrame(
        controller: window,
        nativeRegions: nativeRegions,
        child: library != null && selectFolder != null
            ? Column(
                children: [
                  Expanded(
                    child: LibraryPage(
                      controller: library!,
                      selectFolder: selectFolder!,
                    ),
                  ),
                  ListenableBuilder(
                    listenable: window,
                    builder: (context, _) => window.closeFailed
                        ? Row(
                            children: [
                              Expanded(child: Text(strings.closeFailed)),
                              TextButton(
                                onPressed: window.requestClose,
                                child: Text(strings.retry),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              )
            : LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            strings.appName,
                            style: theme.textTheme.displaySmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            strings.appDescription,
                            style: theme.textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 28),
                          TextButton(
                            key: const ValueKey('about'),
                            onPressed: () => showAboutDialog(
                              context: context,
                              applicationName: strings.appName,
                              applicationVersion: '0.1.0',
                              children: [Text(strings.appDescription)],
                            ),
                            child: Text(strings.aboutApp),
                          ),
                          ListenableBuilder(
                            listenable: window,
                            builder: (context, _) => window.closeFailed
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: Column(
                                      children: [
                                        Text(strings.closeFailed),
                                        TextButton(
                                          onPressed: window.requestClose,
                                          child: Text(strings.retry),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
