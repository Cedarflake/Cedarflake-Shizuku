import 'package:cedarflake_shizuku/features/settings/adapters/native_appearance_preference_store.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';

class MemoryAppearanceStore implements AppearancePreferenceStore {
  String encoded = '';
  bool acceptWrites = true;

  @override
  AppearancePreferences load() =>
      NativeAppearancePreferenceStore.decode(encoded);

  @override
  bool save(AppearancePreferences preferences) {
    if (!acceptWrites) return false;
    encoded = NativeAppearancePreferenceStore.encode(preferences);
    return true;
  }
}
