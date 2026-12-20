import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/desktop_fixture.dart';

void main() {
  test('shortcut replacement rolls back on conflict or failed save and recovers after restart', () {
    final store = MemoryDesktopStore();
    final keys = FakeShortcutRegistry();
    final invoked = <DesktopCommand>[];
    final settings = DesktopSettings(store, keys, invoked.add);
    const action = DesktopCommand.togglePlay;
    expect(settings.assign(action, 'Ctrl+P'), isNull);
    keys.unavailable.add('Ctrl+T');
    expect(settings.assign(action, 'Ctrl+T'), BindingError.unavailable);
    expect(
      settings.assign(DesktopCommand.next, 'Ctrl+P'),
      BindingError.duplicate,
    );
    store.writable = false;
    expect(settings.assign(action, 'Ctrl+J'), BindingError.save);
    expect(keys.active.keys, ['Ctrl+P']);
    keys.active['Ctrl+P']!();
    expect(invoked, [action]);
    settings.dispose();
    expect(keys.active, isEmpty);
    store.writable = true;
    keys.unavailable.add('Ctrl+P');
    final restored = DesktopSettings(store, keys, invoked.add);
    addTearDown(restored.dispose);
    expect(restored.unavailable(action), isTrue);
    keys.unavailable.clear();
    expect(restored.assign(action, 'Ctrl+P'), isNull);
    expect(restored.unavailable(action), isFalse);
    expect(restored.clear(), isTrue);
    expect(keys.active, isEmpty);
    expect(store.saved!.bindings, isEmpty);
  });
}
