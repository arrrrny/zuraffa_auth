import 'dart:io';

import 'package:test/test.dart';

import 'package:zuraffa_auth/src/spec_conformance/spec_conformance.dart';

/// Spec-grammar conformance guard for `specs/001-auth-port/spec.md`
/// (spec 002-spec-grammar-refit, issue #6): the zuraffa-1.0 template
/// grammar, asserted on every `dart test` run so the spec can never
/// silently drift out of the toolchain's contract again.
///
/// Each group asserts ONLY its own grammar element's violations, so a
/// corruption makes exactly the matching group fail (SC-004).
/// Locates the monorepo-rooted [relative] path (e.g.
/// `specs/001-auth-port/spec.md`) by walking up from the current
/// directory, so the test behaves the same from any working directory
/// (repo root or `packages/zuraffa_auth`).
String _repoFilePath(String relative) {
  var dir = Directory.current;
  for (;;) {
    final candidate = File(
      [dir.path, ...relative.split('/')].join(Platform.pathSeparator),
    );
    if (candidate.existsSync()) return candidate.path;
    final parent = dir.parent;
    if (parent.path == dir.path) {
      // Nowhere to walk: let the reader fail with the original relative
      // path so the error names what was not found.
      return relative;
    }
    dir = parent;
  }
}

void main() {
  final source = SpecSource.fromFile(
    _repoFilePath('specs/001-auth-port/spec.md'),
  );

  /// Fails iff [element] produced any violation naming [marker].
  void expectElementOk(
    ConformanceReport report,
    String element,
    List<String> markers,
  ) {
    final hits = report
        .violations()
        .where((v) => markers.any(v.contains))
        .toList();
    expect(
      hits,
      isEmpty,
      reason: '$element is not conformant — ${hits.join(' | ')}',
    );
  }

  ConformanceReport check(String markdown) => SpecConformance.check(
    SpecSource(path: 'fixture', markdown: markdown),
    topics: [],
  );

  group('U1: template version pin (FR-001)', () {
    test('the spec pins **Template Version**: zuraffa-1.0', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'Template Version pin',
        ['Template Version'],
      );
    });
  });

  group('U2: prioritized user stories with Type-marked scenarios (FR-002)', () {
    test('stories exist and every scenario routes by its declared marker', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'user stories + **Type** markers',
        ['user stories', 'acceptance scenarios', '**Type**'],
      );
    });
  });

  group('U3: resolvable FR traces (FR-003)', () {
    test('seam-exercising FRs carry traces and no trace dangles', () {
      expectElementOk(SpecConformance.check(source, topics: []), 'FR traces', [
        'traces',
      ]);
    });
  });

  group('U4: layer contract declarations (FR-004)', () {
    test('AuthService, AuthProvider, SessionPort and the composition root '
        'are declared with name(Params) -> Return signatures', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'Layer Contracts rows',
        ['Layer Contracts'],
      );
    });
  });

  group('U5: key entity declarations (FR-005)', () {
    test('AuthToken, AuthIdentity, AuthSession sit in a 3-column table', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'Key Entities table',
        ['Key Entities'],
      );
    });
  });

  group('U6: success criteria and assumptions (FR-006)', () {
    test('SC entries and the v1 boundary assumptions are present', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'Success Criteria + Assumptions',
        ['Success Criteria', 'Assumptions'],
      );
    });
  });

  group('U7: semantic freeze (FR-007)', () {
    test(
      'every frozen normative topic of the original FRs is still asserted',
      () {
        expectElementOk(SpecConformance.check(source), 'semantic freeze', [
          'frozen normative topic',
        ]);
      },
    );
  });

  group('U9: qualified trace rows resolve by their row prefix (FR-003 '
      'amendment, discovered mid-loop via the strict gate)', () {
    test('Row.method traces resolve when Row is declared', () {
      expectElementOk(
        SpecConformance.check(source, topics: []),
        'qualified traces',
        ['undeclared row', 'dangling'],
      );
    });
  });

  group('U8: one named violation per defect (FR-008)', () {
    late final String fixture;
    setUpAll(() {
      fixture = File(
        'test/fixtures/conformant_spec_fixture.md',
      ).readAsStringSync();
    });

    test('a two-defect spec yields exactly two violations, each naming its '
        'element', () {
      final corrupted = check(
        fixture
            .replaceFirst(
              '**Template Version**: `zuraffa-1.0`',
              '**Template Version**: `legacy-0.9`',
            )
            .replaceFirst('**Type**: acceptance', '**Kind**: acceptance'),
      );
      expect(corrupted.ok, isFalse);
      expect(
        corrupted.violations().length,
        2,
        reason: corrupted.violations().join(' | '),
      );
      expect(
        corrupted.violations().any((v) => v.contains('Template Version')),
        isTrue,
      );
      expect(corrupted.violations().any((v) => v.contains('**Type**')), isTrue);
    });
  });

  group('contract:A1: check(SpecSource) -> ConformanceReport', () {
    late final String fixture;

    setUpAll(() {
      fixture = File(
        'test/fixtures/conformant_spec_fixture.md',
      ).readAsStringSync();
    });

    test('a conformant spec reports ok with an empty violation list', () {
      final report = check(fixture);
      expect(report.ok, isTrue, reason: report.violations().join(' | '));
      expect(report.violations(), isEmpty);
    });

    test(
      'never throws on malformed input — every defect becomes a violation',
      () {
        for (final variant in <String>['', 'not even markdown', '## FR only']) {
          final report = check(variant);
          expect(report.ok, isFalse, reason: variant);
        }
      },
    );

    test('removing the pin names the Template Version element', () {
      final report = check(
        fixture.replaceFirst('**Template Version**: `zuraffa-1.0`', 'gone'),
      );
      expect(
        report.violations().any(
          (v) => v.contains('Template Version pin missing'),
        ),
        isTrue,
        reason: report.violations().join(' | '),
      );
    });

    test('an unmarked scenario names the missing **Type** marker', () {
      final report = check(
        fixture.replaceFirst('**Type**: acceptance', 'nothing'),
      );
      expect(
        report.violations().any((v) => v.contains('carries no **Type**')),
        isTrue,
        reason: report.violations().join(' | '),
      );
    });

    test('a dangling trace names the undeclared row', () {
      final report = check(
        fixture.replaceFirst(
          'traces: AuthService, SessionPort',
          'traces: AuthService, GhostRow',
        ),
      );
      expect(
        report.violations().any((v) => v.contains('undeclared row "GhostRow"')),
        isTrue,
        reason: report.violations().join(' | '),
      );
    });

    test('a malformed signature names the contract row', () {
      final report = check(
        fixture.replaceFirst(
          '`save(PortableSession) -> Future<void>`',
          '`save(PortableSession)`',
        ),
      );
      expect(
        report.violations().any((v) => v.contains('malformed signature')),
        isTrue,
        reason: report.violations().join(' | '),
      );
    });

    test('a missing required entity names the entity', () {
      final report = check(
        fixture.replaceFirst(
          '| AuthToken | `access: String`, `refresh: String` | token bundle |',
          '',
        ),
      );
      expect(
        report.violations().any(
          (v) => v.contains('required entity "AuthToken"'),
        ),
        isTrue,
        reason: report.violations().join(' | '),
      );
    });
  });

  group('contract:A2: ConformanceReport.violations() -> List', () {
    test('exposes an immutable view of the violations', () {
      const report = ConformanceReport(['a', 'b']);
      final list = report.violations();
      expect(list, ['a', 'b']);
      expect(() => list.add('c'), throwsUnsupportedError);
    });

    test('ok mirrors the emptiness of the violation list', () {
      expect(const ConformanceReport([]).ok, isTrue);
      expect(const ConformanceReport(['x']).ok, isFalse);
    });
  });
}
