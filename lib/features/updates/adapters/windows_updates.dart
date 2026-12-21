import 'dart:convert';
import 'dart:io';

import 'package:nativeapi/nativeapi.dart' show Preferences;
import 'package:path/path.dart' as p;

import '../application/app_updates.dart';
import '../domain/windows_release.dart';
import 'github_updates.dart';

class WindowsUpdates implements UpdateHost {
  WindowsUpdates(this.version, {required this.enabled, this.request});

  final UpdateRequest? request;

  final String version;
  final bool enabled;
  final _program = File(Platform.resolvedExecutable).parent;
  Directory? _stage;
  Directory? _handoff;
  GitHubUpdates? _client;
  static const _preference = 'applicationUpdates';
  static const _pending = 'applicationUpdateReceipt';

  Directory get _cache => Directory(
    p.join(
      Platform.environment['LOCALAPPDATA']!,
      'Cedarflake',
      'Shizuku',
      'Updates',
    ),
  );

  T _preferences<T>(T Function(Preferences) operation) {
    final store = Preferences.createWithScope('Cedarflake.Shizuku');
    if (store == null) throw StateError('Preferences unavailable');
    try {
      return operation(store);
    } finally {
      store.dispose();
    }
  }

  @override
  Future<UpdateStartup> start() async {
    const unavailable = (
      build: null,
      automatic: false,
      checked: null,
      lastVersion: null,
      lastSuccess: null,
    );
    if (!enabled || !Platform.isWindows) return unavailable;
    final file = File(p.join(_program.path, 'data', 'shizuku-build.json'));
    if (!await file.exists() || await file.length() > 4096) return unavailable;
    final build = WindowsBuild.parse(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
    if (build.version.toString() != version) return unavailable;
    final mode = await Process.run(p.join(_program.path, 'ShizukuUpdate.exe'), [
      '--detect',
    ]);
    if (mode.exitCode !=
        switch (build.distribution) {
          Distribution.installed => 1,
          Distribution.portable => 2,
          Distribution.msix => 3,
        }) {
      return unavailable;
    }
    if (!build.direct) {
      return (
        build: build,
        automatic: false,
        checked: null,
        lastVersion: null,
        lastSuccess: null,
      );
    }
    bool automatic = false;
    DateTime? checked;
    String? lastVersion;
    bool? success;
    try {
      final raw = _preferences((store) => store.get(_preference, '') ?? '');
      final prefs = raw.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      automatic = prefs['automatic'] != false;
      checked = DateTime.tryParse(prefs['checked'] as String? ?? '');
      final receipt = _preferences((store) => store.get(_pending, '') ?? '');
      if (receipt.isNotEmpty) {
        final data = jsonDecode(receipt) as Map<String, dynamic>;
        final name = data['folder'] as String;
        final next = releaseVersion(data['version']);
        if (next != null &&
            data['distribution'] == build.distribution.name &&
            RegExp(r'^shizuku_[A-Za-z0-9_-]{4,80}$').hasMatch(name)) {
          final folder = Directory(p.join(_cache.path, name));
          await _checkFolder(folder);
          final result = File(p.join(folder.path, 'result'));
          if (await result.exists() && await result.length() < 16) {
            final code = int.tryParse(await result.readAsString());
            lastVersion = next.toString();
            success =
                (code == 0 || code == 3010) &&
                next == build.version &&
                data['commit'] == build.commit &&
                data['run'] == build.run;
            await _clean(folder);
            _preferences((store) => store.set(_pending, ''));
          }
        }
      }
    } catch (_) {
      // An inaccessible preferences store must not silently enable networking.
    }
    return (
      build: build,
      automatic: automatic,
      checked: checked,
      lastVersion: lastVersion,
      lastSuccess: success,
    );
  }

  @override
  bool save(bool automatic, DateTime? checked) {
    try {
      return _preferences(
        (store) => store.set(
          _preference,
          jsonEncode({
            'automatic': automatic,
            'checked': checked?.toIso8601String(),
          }),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<WindowsUpdate?> check(WindowsBuild build) async {
    final client = _client = GitHubUpdates(request: request);
    try {
      return await client.check(build);
    } finally {
      client.close();
      if (_client == client) _client = null;
    }
  }

  @override
  void cancel() {
    _client?.close();
    _client = null;
  }

  @override
  Future<void> download(
    WindowsUpdate update,
    void Function(double) progress,
  ) async {
    final client = _client = GitHubUpdates(request: request);
    Directory? folder;
    try {
      final previous = _stage;
      _stage = null;
      if (previous != null) await _clean(previous);
      await _cache.create(recursive: true);
      await _checkFolder(_cache);
      folder = await _cache.createTemp('shizuku_');
      await _checkFolder(folder);
      await client.download(update, folder, progress);
      if (client != _client) return;
      _stage = folder;
    } finally {
      client.close();
      if (_client == client) _client = null;
      if (folder != null && _stage != folder) await _clean(folder);
    }
  }

  @override
  Future<void> prepare(WindowsUpdate update) async {
    final folder = _stage;
    if (folder == null) throw StateError('No verified package');
    await _checkFolder(folder);
    final target = update.target;
    final asset = update.asset;
    final package = File(p.join(folder.path, asset.name));
    if (!await verifyUpdateFile(package, asset)) throw UpdateIntegrity();
    final helper = await File(p.join(_program.path, 'ShizukuUpdate.exe'))
        .copy(p.join(folder.path, 'ShizukuUpdate.exe'));
    if (target.distribution == Distribution.portable) {
      final engine = await File(p.join(_program.parent.path, 'Update.exe'))
          .copy(p.join(folder.path, 'Update.exe'));
      if (!await verifyUpdateFile(
        engine,
        const UpdateAsset('Update.exe', 5268992, engineDigest),
      )) {
        throw UpdateIntegrity();
      }
    }
    final ready = File(p.join(folder.path, 'ready'));
    if (await ready.exists()) throw UpdateIntegrity();
    await Process.start(
      helper.path,
      [
        '--apply',
        '$pid',
        target.distribution.name,
        target.version.toString(),
        asset.digest,
        '${asset.size}',
        target.productVersion,
      ],
      mode: ProcessStartMode.detached,
      workingDirectory: folder.path,
    );
    for (var i = 0; i < 160; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 75));
      if (!await ready.exists()) continue;
      if (!_preferences(
        (store) => store.set(
          _pending,
          jsonEncode({
            'folder': p.basename(folder.path),
            'version': target.version.toString(),
            'distribution': target.distribution.name,
            'commit': target.commit,
            'run': target.run,
          }),
        ),
      )) {
        throw StateError('Cannot record update');
      }
      _handoff = folder;
      return;
    }
    throw StateError('Update helper did not confirm readiness');
  }

  @override
  Future<void> commit() async {
    final folder = _handoff!;
    await _checkFolder(folder);
    await File(p.join(folder.path, 'commit')).create(exclusive: true);
  }

  @override
  Future<void> dispose() async {
    cancel();
    final folder = _stage;
    _stage = null;
    if (folder != null && folder != _handoff) await _clean(folder);
  }

  Future<void> _checkFolder(Directory folder) async {
    if (!p.equals(await folder.resolveSymbolicLinks(), folder.absolute.path) ||
        (!p.equals(folder.path, _cache.path) &&
            !p.equals(folder.parent.path, _cache.path))) {
      throw UpdateIntegrity();
    }
  }

  Future<void> _clean(Directory folder) async {
    if (!p.equals(folder.parent.path, _cache.path)) throw UpdateIntegrity();
    try {
      await _checkFolder(folder);
      await for (final entry in folder.list(followLinks: false)) {
        final name = p.basename(entry.path);
        if (entry is File &&
            (const {
                  'commit',
                  'ready',
                  'result',
                  'ShizukuUpdate.exe',
                  'Update.exe',
                }.contains(name) ||
                RegExp(
                  r'^(?:CedarflakeShizuku-[a-z0-9.-]+-full\.nupkg|Cedarflake-Shizuku-v[a-z0-9.-]+-windows-x64\.msi)(?:\.partial)?$',
                ).hasMatch(name))) {
          await entry.delete();
        }
      }
      await folder.delete();
    } on FileSystemException {
      // Leave locked or unrelated files alone during shutdown.
    }
  }
}
