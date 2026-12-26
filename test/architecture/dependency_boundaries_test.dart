import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('Shizuku keeps feature, host and composition dependencies separate', () {
    final sources = Map.fromEntries(_sources(Directory('lib')));
    expect(sources, contains('main.dart'));
    expect(_violations(sources), isEmpty);
  });

  test('a conditional export cannot expose a private adapter to the UI', () {
    const page = 'features/music/presentation/pages/page.dart';
    const adapter = 'features/music/adapters/disk.dart';
    final issues = _violations({
      page: '''
        // import 'dart:io';
        export '../../domain/song.dart'
          if (dart.library.io) 'package:cedarflake_shizuku/features/music/adapters/disk.dart';
      ''',
      'features/music/domain/song.dart': '',
      adapter: '',
      'app/desktop/cover.dart':
          "import '../../features/music/adapters/disk.dart';",
      'app/bootstrap/wiring.dart':
          "import '../../features/music/adapters/disk.dart';",
    });
    expect(issues, hasLength(2));
    expect(issues, contains(contains('$page:3')));
    expect(issues, contains(contains('app/desktop/cover.dart')));
  });

  test(
    'ports stay private to workflows even through typed getters or parts',
    () {
      const root = 'features/music';
      final issues = _violations({
        '$root/application/ports/storage.dart':
            'abstract interface class Store {}',
        '$root/application/controller.dart': '''
        import 'ports/storage.dart' as local;
        class Controller {
          final local.Store _private;
          Controller(this._private);
          Future<local.Store> get leaked async => _private;
        }
      ''',
        '$root/presentation/view.dart':
            "import '../application/ports/storage.dart';",
        '$root/domain/model.dart': "part '../presentation/view.dart';",
      });
      expect(issues, hasLength(3));
      expect(issues, contains(contains('leaked')));
      expect(issues, contains(contains('view.dart:1')));
      expect(issues, contains(contains('model.dart:1')));
    },
  );

  test(
    'the UI cannot read a raw file or load a private implementation indirectly',
    () {
      const app = 'app/presentation/page.dart';
      final issues = _violations({
        app: "import 'dart:io'; import '../bootstrap/wiring.dart';",
        'app/bootstrap/wiring.dart':
            "import '../../features/music/adapters/store.dart';",
        'features/music/adapters/store.dart': '',
        'features/music/application/model.dart': "export 'ports/files.dart';",
        'features/music/application/ports/files.dart': '',
        'features/music/domain/model.dart':
            "import '../../music/application/model.dart';",
      });
      expect(issues, hasLength(4));
      expect(issues.where((item) => item.startsWith(app)), hasLength(2));
      expect(issues, contains(contains('domain/model.dart:1')));
      expect(issues, contains(contains('application/model.dart:1')));
    },
  );

  test('forbidden imports and a cycle report the owning source', () {
    const root = 'features/music';
    final issues = _violations({
      '$root/domain/model.dart': "import 'package:flutter/widgets.dart';",
      '$root/application/job.dart': "import 'dart:io';",
      '$root/presentation/view.dart':
          "import 'package:window_manager/window_manager.dart';",
      '$root/adapters/a.dart': "import 'b.dart';",
      '$root/adapters/b.dart': "export 'a.dart';",
    });
    expect(issues, hasLength(4));
    expect(issues, contains(contains('cycle')));
    expect(issues, contains(contains('model.dart:1')));
    expect(issues, contains(contains('job.dart:1')));
    expect(issues, contains(contains('view.dart:1')));
  });
}

Iterable<MapEntry<String, String>> _sources(Directory directory) sync* {
  for (final entry in directory.listSync(followLinks: false)) {
    final name = p.basename(entry.path);
    if (name.startsWith('.')) continue;
    if (entry is Directory) {
      yield* _sources(entry);
    } else if (entry is File && name.endsWith('.dart')) {
      final path = p.relative(entry.path, from: 'lib');
      yield MapEntry(p.split(path).join('/'), entry.readAsStringSync());
    }
  }
}

const _self = 'package:cedarflake_shizuku/';
const _values = {
  'audio/song_identity.dart',
  'audio/inspected_audio.dart',
  'audio/audio_file.dart',
};

String _layer(String path) => switch (path.split('/')) {
  ['features', _, final layer, ...]
      when const {
        'domain',
        'application',
        'presentation',
        'adapters',
      }.contains(layer) =>
    layer,
  ['app', 'presentation', ...] => 'presentation',
  ['app', 'bootstrap', ...] => 'bootstrap',
  ['app', _] ||
  ['app', 'activation', 'activation_controller.dart'] => 'application',
  ['app', ...] => 'host',
  ['audio', ...] => _values.contains(path) ? 'domain' : 'audio',
  ['l10n', ...] => 'l10n',
  ['main.dart'] => 'entry',
  _ => 'unknown',
};

bool _port(String path) =>
    path.contains('/application/ports/') ||
    path.endsWith('_store.dart') && path.contains('/application/') ||
    path.endsWith('_gateway.dart') && path.contains('/application/') ||
    path.endsWith('/application/tag_editor.dart');

const _pureImports = {
  'dart:async',
  'dart:collection',
  'dart:convert',
  'dart:core',
  'dart:math',
  'dart:typed_data',
  'package:path/path.dart',
  'package:pub_semver/pub_semver.dart',
  'package:crypto/crypto.dart',
};

bool _externalAllowed(String source, String uri) {
  final package = uri.split('/').first;
  if (package == 'package:window_manager') {
    return source.startsWith('app/window/');
  }
  if (_pureImports.contains(uri)) return true;
  return switch (_layer(source)) {
    'domain' || 'entry' => false,
    'application' =>
      uri == 'dart:isolate' || uri == 'package:flutter/foundation.dart',
    'presentation' =>
      const {
            'dart:ui',
            'package:flutter',
            'package:flutter_lyric',
            'package:material_ui',
            'package:material_color_utilities',
            'package:material_navigation',
            'package:material_symbols_icons',
          }.contains(package) ||
          (source == 'app/presentation/artwork_provider.dart' &&
              uri == 'dart:io'),
    'adapters' || 'audio' =>
      package != 'dart:ui' &&
          !package.startsWith('package:material_') &&
          (package != 'package:flutter' ||
              uri == 'package:flutter/services.dart' ||
              uri == 'package:flutter/foundation.dart'),
    _ => true,
  };
}

bool _allowed(String source, String target, Directive directive) {
  if (target.contains(':')) return _externalAllowed(source, target);
  final from = _layer(source);
  final to = _layer(target);
  final sameFeature =
      source.split('/').take(2).join('/') ==
      target.split('/').take(2).join('/');
  if (directive is PartDirective && (!sameFeature || from != to)) return false;
  if (from == 'entry') return to == 'bootstrap';
  if (to == 'bootstrap') return from == 'bootstrap';
  if (to == 'adapters') {
    return from == 'bootstrap' || (from == 'adapters' && sameFeature);
  }
  if (_port(target) &&
      (from == 'presentation' || directive is ExportDirective)) {
    return false;
  }
  if (from == 'application' &&
      source.startsWith('features/') &&
      target.startsWith('app/')) {
    return false;
  }
  return switch (from) {
    'domain' => to == 'domain',
    'application' => to == 'domain' || to == 'application',
    'adapters' => const {'audio', 'domain', 'application'}.contains(to),
    'audio' => to == 'audio' || _values.contains(target),
    'presentation' =>
      const {'presentation', 'domain', 'application', 'l10n'}.contains(to) ||
          target.startsWith('app/window/') &&
              !p.posix.basename(target).startsWith('native_') ||
          target == 'app/desktop/desktop_settings.dart',
    'l10n' => to == 'l10n',
    'bootstrap' || 'host' => true,
    _ => false,
  };
}

Iterable<StringLiteral> _uris(Directive directive) sync* {
  if (directive is UriBasedDirective) yield directive.uri;
  if (directive is NamespaceDirective) {
    for (final choice in directive.configurations) {
      yield choice.uri;
    }
  }
}

String _resolve(String source, String uri) {
  if (uri.startsWith(_self)) {
    return p.posix.normalize(uri.substring(_self.length));
  }
  if (uri.startsWith('dart:') || uri.startsWith('package:')) return uri;
  return p.posix.normalize(p.posix.join(p.posix.dirname(source), uri));
}

List<String> _violations(Map<String, String> sources) {
  final issues = <String>[];
  final edges = <String, Set<String>>{};
  final ports = <String>{};
  final returns = <({String location, String name, String type})>[];
  for (final MapEntry(key: source, value: code) in sources.entries) {
    if (_layer(source) == 'unknown') {
      issues.add('$source: missing layer owner');
      continue;
    }
    final parsed = parseString(content: code, path: source);
    String at(AstNode node) =>
        '$source:${parsed.lineInfo.getLocation(node.offset).lineNumber}';
    final imports = edges[source] = <String>{};
    for (final directive in parsed.unit.directives) {
      for (final literal in _uris(directive)) {
        final target = _resolve(
          source,
          Uri.decodeComponent(literal.stringValue!),
        );
        if (!_allowed(source, target, directive)) {
          issues.add(
            '${at(literal)}: ${_layer(source)} cannot depend on $target',
          );
        } else if (!target.contains(':')) {
          if (!sources.containsKey(target)) {
            issues.add('${at(literal)}: missing $target');
          }
          // The Flutter localization generator emits a base/locale import pair.
          if (_layer(source) != 'l10n') imports.add(target);
        }
      }
    }
    if (_layer(source) != 'application') continue;
    for (final node in parsed.unit.declarations.whereType<ClassDeclaration>()) {
      final typeName = node.namePart.typeName.lexeme;
      if (node.interfaceKeyword != null &&
          (_port(source) ||
              typeName.endsWith('Store') ||
              typeName.endsWith('Backend'))) {
        ports.add(typeName);
      }
      if (node.abstractKeyword != null || typeName.startsWith('_')) continue;
      void inspect(String name, TypeAnnotation? type) {
        if (name.startsWith('_') || type == null) return;
        for (final t in _types(type)) {
          returns.add((location: at(t), name: name, type: t.name.lexeme));
        }
      }

      for (final member in node.body.members) {
        if (member is MethodDeclaration) {
          inspect(member.name.lexeme, member.returnType);
        }
        if (member is FieldDeclaration) {
          for (final field in member.fields.variables) {
            inspect(field.name.lexeme, member.fields.type);
          }
        }
      }
    }
  }
  for (final item in returns) {
    if (ports.contains(item.type)) {
      issues.add('${item.location}: ${item.name} exposes ${item.type}');
    }
  }

  _checkCycles(edges, issues);
  return issues;
}

void _checkCycles(Map<String, Set<String>> edges, List<String> issues) {
  final path = <String>[];
  final done = <String>{};
  void visit(String file) {
    if (done.contains(file)) return;
    final index = path.indexOf(file);
    if (index >= 0) {
      issues.add(
        'Dependency cycle: ${[...path.skip(index), file].join(' -> ')}',
      );
      return;
    }
    path.add(file);
    for (final target in edges[file] ?? const <String>{}) {
      visit(target);
    }
    path.removeLast();
    done.add(file);
  }

  edges.keys.forEach(visit);
}

Iterable<NamedType> _types(AstNode node) sync* {
  if (node is NamedType) yield node;
  for (final child in node.childEntities.whereType<AstNode>()) {
    yield* _types(child);
  }
}
