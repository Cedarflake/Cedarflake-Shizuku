import 'package:cedarflake_shizuku/features/settings/application/theme_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/app_theme_mode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the latest selection is published and restored by a new controller',
    () {
      final store = _MemoryThemePreferenceStore();
      final controller = ThemeController(store);
      addTearDown(controller.dispose);
      final observed = <AppThemeMode>[];
      controller.addListener(() => observed.add(controller.mode));

      expect(controller.mode, AppThemeMode.system);
      expect(store.writes, isEmpty);
      expect(controller.selectMode(AppThemeMode.dark), isTrue);
      expect(controller.selectMode(AppThemeMode.light), isTrue);
      expect(controller.mode, AppThemeMode.light);
      expect(observed, [AppThemeMode.dark, AppThemeMode.light]);

      final restored = ThemeController(store);
      addTearDown(restored.dispose);
      expect(restored.mode, AppThemeMode.light);
    },
  );

  test('a rejected write keeps the selection and the same mode can retry', () {
    final store = _MemoryThemePreferenceStore()..acceptWrites = false;
    final controller = ThemeController(store);
    addTearDown(controller.dispose);
    final observed = <AppThemeMode>[];
    controller.addListener(() => observed.add(controller.mode));

    expect(controller.selectMode(AppThemeMode.dark), isFalse);
    expect(controller.mode, AppThemeMode.dark);
    expect(store.value, AppThemeMode.system);

    store.acceptWrites = true;
    expect(controller.selectMode(AppThemeMode.dark), isTrue);
    expect(store.writes, [AppThemeMode.dark, AppThemeMode.dark]);
    expect(store.value, AppThemeMode.dark);
    expect(observed, [AppThemeMode.dark]);
  });
}

class _MemoryThemePreferenceStore implements ThemePreferenceStore {
  AppThemeMode value = AppThemeMode.system;
  bool acceptWrites = true;
  final writes = <AppThemeMode>[];

  @override
  AppThemeMode load() => value;

  @override
  bool save(AppThemeMode mode) {
    writes.add(mode);
    if (!acceptWrites) return false;
    value = mode;
    return true;
  }
}
