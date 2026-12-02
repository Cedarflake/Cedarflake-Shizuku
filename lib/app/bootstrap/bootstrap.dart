import 'package:flutter/widgets.dart';

import '../presentation/shizuku_app.dart';
import '../window/native_window_backend.dart';
import '../window/window_controller.dart';

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _ApplicationHost());
}

class _ApplicationHost extends StatefulWidget {
  const _ApplicationHost();

  @override
  State<_ApplicationHost> createState() => _ApplicationHostState();
}

class _ApplicationHostState extends State<_ApplicationHost> {
  late final WindowController _window;

  @override
  void initState() {
    super.initState();
    final backend = NativeWindowBackend.create();
    _window = WindowController(backend);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) backend.show();
    });
  }

  @override
  Widget build(BuildContext context) => ShizukuApp(window: _window);

  @override
  void dispose() {
    _window.dispose();
    super.dispose();
  }
}
