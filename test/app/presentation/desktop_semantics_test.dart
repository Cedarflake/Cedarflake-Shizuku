import 'package:flutter_test/flutter_test.dart';

import '../../support/desktop_semantics_binding.dart';

void main() {
  test(
    'orphaned updates fail even when the previous screen is still valid',
    () {
      final tree = RetainedTraversal()
        ..apply({
          0: [1],
          1: [],
        });
      tree.apply({
        1: [2],
        2: [],
      });
      expect(() => tree.apply({3: []}), throwsA(isA<TestFailure>()));
      tree.apply({1: []});
      expect(
        () => tree.apply({
          1: [2],
        }),
        throwsA(isA<TestFailure>()),
      );
    },
  );

  test('a moved subtree must supply its descendants again', () {
    final tree = RetainedTraversal()
      ..apply({
        0: [1, 2],
        1: [3],
        2: [],
        3: [4],
        4: [],
      });
    expect(
      () => tree.apply({
        2: [3],
        3: [4],
      }),
      throwsA(isA<TestFailure>()),
    );
    tree.apply({
      2: [3],
      3: [4],
      4: [],
    });
    expect(
      () => tree.apply({
        1: [3],
        2: [3],
        3: [4],
        4: [],
      }),
      throwsA(isA<TestFailure>()),
    );
  });
}
