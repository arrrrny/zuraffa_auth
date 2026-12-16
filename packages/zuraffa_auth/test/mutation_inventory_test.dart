import 'dart:io';

import 'package:test/test.dart';

/// The mutation gate grades only what `mutation-scope.xml` scopes; every other
/// hand-written source is a recorded gap in `mutation-sweep-backlog.txt`.
/// Nothing else compares that inventory against `lib/`, so it drifts silently
/// when a source is added or a backlog entry goes stale. This test keeps it
/// honest: every source under `lib/src` is generated, a pure re-export barrel
/// (no behavior of its own to mutate), scoped, or backlogged.
void main() {
  test('mutation scope ∪ backlog covers every hand-written lib/src source', () {
    final root = Directory.current.path;
    final inventory = {
      ..._scoped('$root/mutation-scope.xml'),
      ..._backlog('$root/mutation-sweep-backlog.txt'),
    };

    final uncovered = <String>[];
    for (final entity in Directory('$root/lib/src').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.substring(root.length + 1);
      if (_generated(entity) || _pureReExports(entity)) continue;
      if (!inventory.contains(path)) uncovered.add(path);
    }

    expect(
      uncovered,
      isEmpty,
      reason:
          'add each source to mutation-scope.xml once its tests kill every '
          'mutant, or to mutation-sweep-backlog.txt as a known gap',
    );
  });
}

/// Paths scoped by the mutation gate's `<file>` entries.
Set<String> _scoped(String path) =>
    RegExp(r'<file>\s*([^<]+?)\s*</file>')
        .allMatches(File(path).readAsStringSync())
        .map((match) => match.group(1)!)
        .toSet();

/// Paths the backlog records as known gaps (one per line, `#` comments).
Set<String> _backlog(String path) =>
    File(path)
        .readAsLinesSync()
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .toSet();

/// Zorphy output carries no hand-written behavior to mutate.
bool _generated(File file) =>
    file.path.endsWith('.zorphy.dart') ||
    file.readAsLinesSync().first.startsWith('// Auto-generated');

/// A barrel only re-exports code owned (and mutated) where it is defined.
bool _pureReExports(File file) {
  for (final line in file.readAsLinesSync()) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('//')) continue;
    if (trimmed.startsWith('export ') ||
        trimmed.startsWith('import ') ||
        trimmed.startsWith('part ') ||
        trimmed == 'library;') {
      continue;
    }
    return false;
  }
  return true;
}
