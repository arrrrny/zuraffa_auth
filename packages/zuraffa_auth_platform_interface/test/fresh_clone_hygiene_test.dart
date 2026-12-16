import 'dart:io';

import 'package:test/test.dart';

/// Fresh-clone hygiene for the fleet pubspecs (#22).
///
/// The member pubspecs' `dependency_overrides` resolve the family siblings
/// (`zuraffa`, `zuraffa_session`) to checkouts OUTSIDE this repository
/// (`../../../zuraffa`, `../../../zuraffa_session`). Those targets exist only
/// where the fleet checkouts sit side by side on the maintainer machine, and
/// the fleet tooling (`../zuraffa/scripts/update_fleet.sh`) regenerates the
/// override blocks — so a committed pubspec edit is not durable. The blessed
/// CI/dev-clone setup (PUBLISH.md, #22) is to strip ONLY those two stanzas
/// with `scripts/strip_fleet_overrides.sh` before `pub get` / `analyze` /
/// `test` / `publish --dry-run`; the in-repo dev overrides
/// (`path: ../zuraffa_auth`, `path: ../zuraffa_auth_platform_interface`) and the fleet
/// `xml` pin stay — the per-member package-hygiene tests pin the in-repo
/// paths.
///
/// Everything here runs against a TEMP COPY of the fleet pubspecs: on the
/// maintainer checkout the fleet tooling legitimately re-adds the sibling
/// stanzas, so the working tree is not the thing under test — the blessed
/// strip is.
const _stripScript = 'scripts/strip_fleet_overrides.sh';

final _overridesHeader = RegExp(r'^dependency_overrides:\s*$');
final _overrideKey = RegExp(r'^  ([A-Za-z0-9_]+):');
final _overridePath = RegExp(r'^\s+path:\s*(\S+)\s*$');

/// Walks up from the current directory to the repo root (the directory that
/// owns `packages/` and `scripts/`).
Directory _findRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    if (File('${dir.path}/packages/zuraffa_auth/pubspec.yaml').existsSync() &&
        Directory('${dir.path}/scripts').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      fail('repo root not found above ${Directory.current.path}');
    }
    dir = parent;
  }
}

/// Every fleet pubspec, as a path relative to the repo root: each member
/// package plus the example app when it exists.
List<String> _fleetPubspecRels(Directory repoRoot) {
  final rels = <String>[];
  final packages = Directory('${repoRoot.path}/packages');
  final entries = packages.listSync()..sort((a, b) => a.path.compareTo(b.path));
  for (final entry in entries) {
    if (entry is! Directory) continue;
    final name = entry.path.split('/').last;
    rels.add('packages/$name/pubspec.yaml');
    // Only a real example app carries an example/pubspec.yaml. Some members
    // ship a README-only example/ dir (pana docs, ea6787d) with no pubspec —
    // keying on the file, not the directory, keeps the walk from chasing a
    // pubspec that was never there.
    if (File('${entry.path}/example/pubspec.yaml').existsSync()) {
      rels.add('packages/$name/example/pubspec.yaml');
    }
  }
  return rels;
}

/// The dependency_overrides block of a pubspec, as its entry keys (e.g.
/// `zuraffa_auth`, `xml`) and its `path:` values.
({List<String> keys, List<String> paths}) _overridesOf(String pubspecText) {
  final keys = <String>[];
  final paths = <String>[];
  var inside = false;
  for (final line in pubspecText.split('\n')) {
    if (_overridesHeader.hasMatch(line)) {
      inside = true;
    } else if (line.isNotEmpty && !line.startsWith(' ')) {
      inside = false; // the next top-level key ends the block
    } else if (inside) {
      final key = _overrideKey.firstMatch(line);
      final path = _overridePath.firstMatch(line);
      if (key != null) keys.add(key.group(1)!);
      if (path != null) paths.add(path.group(1)!);
    }
  }
  return (keys: keys, paths: paths);
}

/// Copies the strip script and the fleet pubspecs into a temp tree shaped
/// like the repo, runs the strip there, and returns the temp root plus the
/// process result.
({Directory root, ProcessResult result}) _strippedTempCopy(Directory repoRoot) {
  final script = File('${repoRoot.path}/$_stripScript');
  expect(
    script.existsSync(),
    isTrue,
    reason:
        '$_stripScript is missing — it is the blessed CI/dev-clone '
        'setup that makes the fleet pubspecs resolvable on any machine '
        'without the sibling checkouts (#22, PUBLISH.md)',
  );
  final temp = Directory.systemTemp.createTempSync('zuraffa-fresh-clone-');
  addTearDown(() => temp.deleteSync(recursive: true));
  Directory('${temp.path}/scripts').createSync(recursive: true);
  File(
    '${temp.path}/$_stripScript',
  ).writeAsStringSync(script.readAsStringSync());
  for (final rel in _fleetPubspecRels(repoRoot)) {
    final target = File('${temp.path}/$rel');
    target.parent.createSync(recursive: true);
    target.writeAsStringSync(File('${repoRoot.path}/$rel').readAsStringSync());
  }
  final result = Process.runSync('bash', [
    '${temp.path}/$_stripScript',
    temp.path,
  ]);
  return (root: temp, result: result);
}

void main() {
  final repoRoot = _findRepoRoot();
  final pubspecRels = _fleetPubspecRels(repoRoot);

  test('the fleet walk covers every member pubspec plus the example', () {
    expect(
      pubspecRels,
      containsAll(<String>[
        'packages/zuraffa_auth/pubspec.yaml',
        'packages/zuraffa_auth_platform_interface/pubspec.yaml',
        'packages/zuraffa_auth_android/pubspec.yaml',
        'packages/zuraffa_auth_ios/pubspec.yaml',
        'packages/zuraffa_auth_macos/pubspec.yaml',
        'packages/zuraffa_auth_firebase/pubspec.yaml',
        'packages/zuraffa_auth/example/pubspec.yaml',
      ]),
    );
  });

  test('after the blessed strip every dependency_overrides path resolves '
      'inside the repo (#22)', () {
    final prep = _strippedTempCopy(repoRoot);
    expect(
      prep.result.exitCode,
      0,
      reason:
          'strip failed: stdout=${prep.result.stdout} '
          'stderr=${prep.result.stderr}',
    );
    for (final rel in pubspecRels) {
      final pubspec = File('${prep.root.path}/$rel');
      for (final path in _overridesOf(pubspec.readAsStringSync()).paths) {
        final resolved = Uri.file(
          '${pubspec.parent.path}/',
        ).resolve(path).toFilePath();
        expect(
          resolved.startsWith('${prep.root.path}/'),
          isTrue,
          reason:
              '$rel: override path "$path" resolves outside the repo '
              '($resolved) — a fresh clone cannot resolve it (#22)',
        );
        expect(
          Directory(resolved).existsSync(),
          isTrue,
          reason: '$rel: override path "$path" does not exist ($resolved)',
        );
      }
    }
  });

  test('the strip drops only the zuraffa/zuraffa_session stanzas and is '
      'idempotent (#22)', () {
    final before = <String, List<String>>{
      for (final rel in pubspecRels)
        rel: _overridesOf(
          File('${repoRoot.path}/$rel').readAsStringSync(),
        ).keys,
    };

    final prep = _strippedTempCopy(repoRoot);
    expect(
      prep.result.exitCode,
      0,
      reason:
          'strip failed: stdout=${prep.result.stdout} '
          'stderr=${prep.result.stderr}',
    );

    final firstPass = <String, String>{};
    for (final rel in pubspecRels) {
      final text = File('${prep.root.path}/$rel').readAsStringSync();
      firstPass[rel] = text;
      final expected = before[rel]!
          .where((key) => key != 'zuraffa' && key != 'zuraffa_session')
          .toList();
      expect(
        _overridesOf(text).keys,
        expected,
        reason:
            '$rel: only the out-of-repo zuraffa/zuraffa_session '
            'stanzas may be dropped — the in-repo dev overrides and the '
            'fleet xml pin are pinned by the package-hygiene tests',
      );
    }

    final second = Process.runSync('bash', [
      '${prep.root.path}/$_stripScript',
      prep.root.path,
    ]);
    expect(second.exitCode, 0, reason: 'second strip failed: ${second.stderr}');
    for (final rel in pubspecRels) {
      expect(
        File('${prep.root.path}/$rel').readAsStringSync(),
        firstPass[rel],
        reason: '$rel: the strip must be idempotent',
      );
    }
  });
}
