import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../application/ports/library_sort_store.dart';
import '../domain/library_browse.dart';

class NativeLibrarySortStore implements LibrarySortStore {
  const NativeLibrarySortStore();

  T? _use<T>(LibrarySection section, T Function(Preferences, String) action) {
    try {
      final preferences = Preferences.createWithScope('Cedarflake.Shizuku');
      if (preferences == null) return null;
      try {
        return action(preferences, 'libraryOrder.${section.name}');
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  LibrarySort? load(LibrarySection section) =>
      _use<LibrarySort?>(section, (prefs, key) {
        final value = prefs.get(key, '');
        for (final order in TrackOrder.values) {
          if (value == order.name || value == '-${order.name}') {
            return (order: order, descending: value != order.name);
          }
        }
        return null;
      });

  @override
  bool save(LibrarySection section, LibrarySort sort) =>
      _use(
        section,
        (prefs, key) => prefs.set(
          key,
          sort.descending ? '-${sort.order.name}' : sort.order.name,
        ),
      ) ??
      false;
}
