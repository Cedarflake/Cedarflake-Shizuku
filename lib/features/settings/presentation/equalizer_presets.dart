import 'package:flutter/foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/domain/equalizer.dart';
import 'settings_section.dart';

Map<String, String> presetLabels(AppLocalizations s, EqualizerSettings eq) => {
  for (final preset in EqualizerPreset.values)
    preset.name: switch (preset) {
      EqualizerPreset.flat => s.r8EqFlat,
      EqualizerPreset.pop => s.r8EqPop,
      EqualizerPreset.rock => s.r8EqRock,
      EqualizerPreset.electronic => s.r8EqElectronic,
      EqualizerPreset.classical => s.r8EqClassical,
      EqualizerPreset.jazz => s.r8EqJazz,
      EqualizerPreset.vocal => s.r8EqVocal,
      EqualizerPreset.bass => s.r8EqBass,
      EqualizerPreset.treble => s.r8EqTreble,
      EqualizerPreset.custom => s.r8EqCustom,
    },
  for (final name in eq.presets.keys) EqualizerSettings.savedId(name): name,
};

Future<void> saveEqualizerPreset(
  BuildContext context,
  ValueListenable<EqualizerSettings> settings,
  ValueChanged<EqualizerSettings> onChanged,
  String? device, {
  String? rename,
}) async {
  final s = AppLocalizations.of(context);
  final reserved = presetLabels(s, const EqualizerSettings()).values;
  var input = rename ?? '';
  final name = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final duplicate =
            reserved.contains(input) ||
            settings.value.containsName(input, except: rename);
        final valid = input.isNotEmpty && !duplicate && input != rename;
        void save() {
          if (valid) Navigator.pop(context, input);
        }

        return AlertDialog(
          scrollable: true,
          title: Text(rename == null ? s.r8EqSaveAs : s.r8EqRename),
          content: TextFormField(
            initialValue: rename,
            autofocus: true,
            decoration: InputDecoration(
              labelText: s.r8EqPresetName,
              border: const OutlineInputBorder(),
              errorText: duplicate ? s.r8EqPresetExists : null,
            ),
            onChanged: (value) => update(() => input = value.trim()),
            onFieldSubmitted: (_) => save(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.libraryCancel),
            ),
            FilledButton(
              onPressed: valid ? save : null,
              child: Text(s.saveChanges),
            ),
          ],
        );
      },
    ),
  );
  if (name == null || !context.mounted) return;
  onChanged(
    rename == null
        ? settings.value.saveAs(device, name)
        : settings.value.rename(rename, name),
  );
}

class SavedEqualizerPresets extends StatelessWidget {
  const SavedEqualizerPresets({
    super.key,
    required this.settings,
    required this.onChanged,
    required this.device,
  });

  final ValueListenable<EqualizerSettings> settings;
  final ValueChanged<EqualizerSettings> onChanged;
  final String? device;

  Future<void> _confirm(
    BuildContext context,
    String name, {
    required bool delete,
  }) async {
    final s = AppLocalizations.of(context);
    final gains = settings.value.profileFor(device).gains;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          delete ? s.r8EqConfirmDelete(name) : s.r8EqConfirmOverwrite(name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.libraryCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(delete ? s.r8EqDelete : s.saveChanges),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    onChanged(
      delete
          ? settings.value.delete(name)
          : settings.value.overwrite(name, gains),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final state = settings.value;
    final selection = state.profileFor(device).selection;
    return SettingsSection(
      title: s.r8EqSaved,
      children: [
        for (final name in state.presets.keys)
          ListTile(
            key: ValueKey(name),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 4,
            ),
            leading: const Icon(Symbols.equalizer_rounded),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            selected: EqualizerSettings.savedId(name) == selection,
            onTap: () => onChanged(
              settings.value.select(device, EqualizerSettings.savedId(name)),
            ),
            trailing: ActionMenuButton(
              tooltip: s.r8EqActions,
              children: [
                MenuItemButton(
                  leadingIcon: const Icon(Symbols.save_rounded),
                  onPressed: () => _confirm(context, name, delete: false),
                  child: Text(s.r8EqOverwrite),
                ),
                MenuItemButton(
                  leadingIcon: const Icon(Symbols.edit_rounded),
                  onPressed: () => saveEqualizerPreset(
                    context,
                    settings,
                    onChanged,
                    device,
                    rename: name,
                  ),
                  child: Text(s.r8EqRename),
                ),
                MenuItemButton(
                  leadingIcon: const Icon(Symbols.delete_rounded),
                  onPressed: () => _confirm(context, name, delete: true),
                  child: Text(s.r8EqDelete),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
