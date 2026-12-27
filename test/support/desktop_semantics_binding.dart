import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Checks the incremental traversal updates delivered to a desktop embedder.
/// Inspecting only the final widget tree misses invalid intermediate updates.
final class DesktopSemanticsBinding extends AutomatedTestWidgetsFlutterBinding {
  final _tree = RetainedTraversal();

  @override
  void reset() {
    super.reset();
    _tree.clear();
  }

  @override
  ui.SemanticsUpdateBuilder createSemanticsUpdateBuilder() =>
      _CheckedUpdate(super.createSemanticsUpdateBuilder(), _tree);
}

final class _CheckedUpdate extends Fake implements ui.SemanticsUpdateBuilder {
  _CheckedUpdate(this._delegate, this._tree);

  final ui.SemanticsUpdateBuilder _delegate;
  final RetainedTraversal _tree;
  final _children = <int, List<int>>{};

  // Forward every SDK field unchanged. The Windows AX bridge uses traversal
  // edges, not paint order, to link overlay children to their controls.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #updateNode) {
      return super.noSuchMethod(invocation);
    }
    final args = invocation.namedArguments;
    final id = args[#id] as int;
    _children[id] = List.of(args[#childrenInTraversalOrder] as List<int>);
    return Function.apply(
      _delegate.updateNode,
      invocation.positionalArguments,
      args,
    );
  }

  @override
  void updateCustomAction({
    required int id,
    String? label,
    String? hint,
    int overrideId = -1,
  }) {
    _delegate.updateCustomAction(
      id: id,
      label: label,
      hint: hint,
      overrideId: overrideId,
    );
  }

  @override
  ui.SemanticsUpdate build() {
    _tree.apply(_children);
    return _delegate.build();
  }
}

/// Windows removes a moved subtree before attaching it to the new parent.
/// Even unchanged descendants in that subtree must be sent again.
final class RetainedTraversal {
  final _nodes = <int, List<int>>{};
  int _batch = 0;

  void clear() {
    _nodes.clear();
    _batch = 0;
  }

  void apply(Map<int, List<int>> updates) {
    if (updates.isEmpty) return;
    _batch++;
    final parents = {
      for (final entry in _nodes.entries)
        for (final child in entry.value) child: entry.key,
    };
    final next = Map.of(_nodes);
    void retire(int id) {
      final old = next.remove(id);
      if (old == null) return;
      for (final child in old) {
        retire(child);
      }
    }

    for (final entry in updates.entries) {
      for (final child in entry.value) {
        final previous = parents[child];
        if (previous == null || previous == entry.key) continue;
        retire(child);
        if (next[previous] case final siblings?) {
          next[previous] = [...siblings]..remove(child);
        }
      }
    }
    next.addAll(updates);
    final reached = <int>{};
    void visit(int id, int? parent) {
      if (!reached.add(id)) {
        throw TestFailure(
          'Semantics update $_batch visits $id twice (parent $parent)',
        );
      }
      final children = next[id];
      if (children == null) {
        throw TestFailure(
          'Semantics update $_batch omitted node $id under $parent',
        );
      }
      for (final child in children) {
        visit(child, id);
      }
    }

    visit(0, null);
    final detached = updates.keys.where((id) => !reached.contains(id));
    if (detached.isNotEmpty) {
      throw TestFailure(
        'Semantics update $_batch contains unreachable nodes: $detached',
      );
    }
    _nodes
      ..clear()
      ..addEntries(next.entries.where((e) => reached.contains(e.key)));
  }
}
