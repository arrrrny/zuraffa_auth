import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The federated blueprint (ZFA019) is a release property, not a one-time
/// cleanup: this test reads the committed manifests and launch CI and fails
/// when any of them drifts back to the un-federated shape.
///
/// It runs from a member directory (the workspace's own CI runs each member's
/// suite from its package root), so the workspace root is found by walking up
/// to the pubspec that declares `workspace:`.
Directory workspaceRoot() {
  var directory = Directory.current.absolute;
  for (var depth = 0; depth < 4; depth++) {
    final pubspec = File('${directory.path}/pubspec.yaml');
    if (pubspec.existsSync() &&
        RegExp(
          r'^workspace:',
          multiLine: true,
        ).hasMatch(pubspec.readAsStringSync())) {
      return directory;
    }
    directory = directory.parent;
  }
  fail('no workspace root above ${Directory.current.path}');
}

YamlMap readYaml(Directory root, String relativePath) {
  final file = File('${root.path}/$relativePath');
  expect(file.existsSync(), isTrue, reason: '$relativePath must exist');
  return loadYaml(file.readAsStringSync()) as YamlMap;
}

String readText(Directory root, String relativePath) {
  final file = File('${root.path}/$relativePath');
  expect(file.existsSync(), isTrue, reason: '$relativePath must exist');
  return file.readAsStringSync();
}

void main() {
  late Directory root;

  setUpAll(() {
    root = workspaceRoot();
  });

  test('the app-facing package endorses every platform implementation', () {
    final pubspec = readYaml(root, 'packages/zuraffa_auth/pubspec.yaml');
    final flutter = pubspec['flutter'] as YamlMap;
    final plugin = flutter['plugin'] as YamlMap;
    final platforms = plugin['platforms'] as YamlMap;

    const expected = <String, String>{
      'android': 'zuraffa_auth_android',
      'ios': 'zuraffa_auth_ios',
      'macos': 'zuraffa_auth_macos',
    };
    for (final entry in expected.entries) {
      final platform = platforms[entry.key] as YamlMap?;
      expect(
        platform?['default_package'],
        entry.value,
        reason: '${entry.key} must endorse ${entry.value}',
      );
      expect(
        File('${root.path}/packages/${entry.value}/pubspec.yaml').existsSync(),
        isTrue,
        reason: '${entry.value} is endorsed but does not exist',
      );
    }
  });

  test('every workspace member shares the family version', () {
    final rootPubspec = readYaml(root, 'pubspec.yaml');
    final members = (rootPubspec['workspace'] as YamlList).cast<String>();
    expect(members, isNotEmpty);
    final versions = <String, Object?>{};
    for (final member in members) {
      versions[member] = readYaml(root, '$member/pubspec.yaml')['version'];
    }
    expect(
      versions.values.toSet(),
      hasLength(1),
      reason: 'federated members publish together: $versions',
    );
  });

  test('the platform interface declares the platform contract', () {
    final source = readText(
      root,
      'packages/zuraffa_auth_platform_interface/lib/src/auth_platform_port.dart',
    );
    expect(source, contains('ZfaPlatformPort'));
    expect(source, contains('verifyToken'));
  });

  test('AuthModule.stop() disposes the platform contract', () {
    final source = readText(
      root,
      'packages/zuraffa_auth/lib/src/auth_module.dart',
    );
    expect(source, contains('Future<void> stop('));
    expect(source, contains('dispose('));
  });

  test('the launch CI is a SHA-pinned zuraffa_ci caller', () {
    final source = readText(root, '.github/workflows/ci.yml');
    expect(source, contains('permissions:'));
    expect(source, contains('contents: read'));
    expect(
      source,
      contains(
        RegExp(
          r'arrrrny/zuraffa_ci/\.github/workflows/'
          r'reusable-federated-plugin\.yml@[0-9a-f]{40}',
        ),
      ),
    );
    for (final match in RegExp(r'uses:\s*([^\s#]+)').allMatches(source)) {
      expect(
        match.group(1),
        matches(RegExp(r'@[0-9a-f]{40}$')),
        reason: 'every action must be SHA-pinned',
      );
    }
  });

  test('the mutation gate is wired as a SHA-pinned caller', () {
    final source = readText(root, '.github/workflows/mutation.yml');
    expect(
      source,
      contains(
        RegExp(
          r'arrrrny/zuraffa_mutation_gate/\.github/workflows/'
          r'reusable-mutation\.yml@[0-9a-f]{40}',
        ),
      ),
    );
    expect(source, contains('mode: sharded'));
  });
}
