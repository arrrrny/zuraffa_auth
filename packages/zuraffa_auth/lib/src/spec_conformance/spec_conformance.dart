/// Spec-grammar conformance guard (spec 002-spec-grammar-refit).
///
/// Audits a spec markdown document against the zuraffa-1.0 template grammar —
/// the elements `zfa tdd plan` gates on — and reports one named violation per
/// defect. Pure Dart: line-oriented regex scans mirroring the toolchain
/// parser's key rules (fenced code blocks are documentation, never
/// declarations).
library;

import 'dart:io';

/// The spec file under audit.
class SpecSource {
  /// Repo-relative path the text was loaded from.
  final String path;

  /// Full file text as loaded from disk.
  final String markdown;

  const SpecSource({required this.path, required this.markdown});

  factory SpecSource.fromFile(String path) =>
      SpecSource(path: path, markdown: File(path).readAsStringSync());
}

/// The audit result; [ok] is true iff [violations] is empty.
class ConformanceReport {
  final List<String> _violations;

  const ConformanceReport(this._violations);

  bool get ok => _violations.isEmpty;

  /// The declared contract row list (an immutable view).
  List<String> violations() => List.unmodifiable(_violations);
}

/// The `check(SpecSource) -> ConformanceReport` subject.
abstract final class SpecConformance {
  /// The template grammar in force (the toolchain's sole known version).
  static const String templateVersion = 'zuraffa-1.0';

  /// Scenario routing kinds (the declared behavior kinds).
  static const Set<String> routingKinds = {
    'acceptance',
    'widget',
    'unit',
    'theme',
    'ffi',
    'platform',
  };

  /// A seam/contract name an FR mentions obliges it to carry `traces:`.
  static const List<String> seamNames = [
    'AuthService',
    'AuthProvider',
    'SessionPort',
    'registerAuthDependencies',
    'AuthToken',
    'AuthIdentity',
    'AuthSession',
  ];

  /// Contract rows the audited service spec must declare.
  static const List<String> requiredContractRows = [
    'AuthService',
    'AuthProvider',
    'SessionPort',
    'registerAuthDependencies',
  ];

  /// Entities the audited service spec must declare.
  static const List<String> requiredEntities = [
    'AuthToken',
    'AuthIdentity',
    'AuthSession',
  ];

  /// Frozen normative topics from the original 001 FRs and its v1
  /// boundaries: each must remain asserted in the refined spec (semantic
  /// freeze — grammar refits never redefine behavior).
  static const List<String> frozenTopics = [
    'must raise the typed authexception.unknownprovider',
    'failed sign-ins must persist nothing',
    'now + refreshwindowms >= expiresat',
    'must never be refreshed',
    'not_signed_in',
    'refresh_failed',
    'unknown_provider',
    'best-effort',
    'authjson',
    'auth-<providerid>-<subject>',
    'createdat == updatedat',
    'round-trip tojson → fromjson preserving every field',
    'copywith must replace only the given fields',
    'lazy singleton',
    'filesessionstore',
    'multi-session / multi-account support',
  ];

  static final RegExp _fenced = RegExp(
    r'^[ \t]*```[^\r\n]*(?:\r?\n|$)[\s\S]*?^[ \t]*```[ \t]*$',
    multiLine: true,
  );
  static final RegExp _templatePin = RegExp(
    r'^\s*\*\*Template Version\*\*:\s*`?([^`\n]+?)`?\s*$',
    caseSensitive: false,
  );
  static final RegExp _storyHeading = RegExp(
    r'^#{2,6}\s+User Story\b.*\(Priority:\s*P\d',
    caseSensitive: false,
  );
  static final RegExp _scenarioHeader = RegExp(
    r'^\s*(\d+(?:\.\d+)*)\.?\s*(?:\*\*)?Given(?:\*\*)?',
  );
  static final RegExp _typeMarker = RegExp(r'^\s*\*\*Type\*\*:\s*(\S+)\s*$');
  static final RegExp _heading = RegExp(r'^#{1,6}\s');
  static final RegExp _frBullet = RegExp(r'^\s*[-*]\s+\*\*FR-\d+\*\*:');
  static final RegExp _frId = RegExp(r'\*\*(FR-\d+)\*\*');
  static final RegExp _tracesLine = RegExp(
    r'^\s+traces:\s*(.+)$',
    multiLine: true,
  );
  static final RegExp _contractBullet = RegExp(
    r'^\s*[-*]\s+`([^`]+)`:\s*(.+)$',
  );
  static final RegExp _layerContractsHeading = RegExp(
    r'^#{1,6}\s+Layer Contracts\b',
    caseSensitive: false,
  );
  static final RegExp _keyEntitiesHeading = RegExp(
    r'^#{1,6}\s+Key Entities\b',
    caseSensitive: false,
  );
  static final RegExp _successCriteriaHeading = RegExp(
    r'^#{1,6}\s+Success Criteria\b',
    caseSensitive: false,
  );
  static final RegExp _assumptionsHeading = RegExp(
    r'^#{1,6}\s+Assumptions\b',
    caseSensitive: false,
  );
  static final RegExp _entityHeaderRow = RegExp(
    r'^\|\s*Entity\s*\|\s*Fields\s*\|\s*Purpose\s*\|\s*$',
    caseSensitive: false,
  );
  static final RegExp _signature = RegExp(r'^.+\([^)]*\)\s*->\s*.+$');

  /// Audits [source] against the grammar; every defect becomes one violation
  /// naming the element. Never throws on malformed input.
  static ConformanceReport check(
    SpecSource source, {
    List<String> topics = frozenTopics,
  }) {
    final violations = <String>[];
    final blanked = source.markdown
        .replaceAll('\r\n', '\n')
        .replaceAllMapped(
          _fenced,
          (m) => '\n' * '\n'.allMatches(m.group(0)!).length,
        );
    final lines = blanked.split('\n');

    _checkTemplatePin(lines, violations);
    _checkStoriesAndTypeMarkers(lines, violations);
    final declaredRows = _checkLayerContractsAndEntities(lines, violations);
    _checkSections(lines, violations);
    _checkTraces(lines, declaredRows, violations);
    _checkSemanticFreeze(blanked, topics, violations);

    return ConformanceReport(violations);
  }

  static void _checkTemplatePin(List<String> lines, List<String> out) {
    for (final line in lines) {
      final m = _templatePin.firstMatch(line);
      if (m == null) continue;
      final value = m.group(1)!.trim();
      if (value != templateVersion) {
        out.add(
          'Template Version pin declares "$value" — expected "$templateVersion"',
        );
      }
      return;
    }
    out.add(
      'Template Version pin missing — expected '
      '**Template Version**: `$templateVersion` in the metadata header',
    );
  }

  static void _checkStoriesAndTypeMarkers(
    List<String> lines,
    List<String> out,
  ) {
    final storyCount = lines.where(_storyHeading.hasMatch).length;
    if (storyCount == 0) {
      out.add(
        'no prioritized user stories — expected "### User Story n - '
        'title (Priority: P1)" sections',
      );
    }
    var inScenario = false;
    var scenarioLine = 0;
    var scenarioNo = 0;
    var markers = 0;
    void endScenario() {
      if (inScenario && markers == 0) {
        out.add(
          'acceptance scenario at line $scenarioLine carries no '
          '**Type** routing marker',
        );
      }
      inScenario = false;
      markers = 0;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNo = i + 1;
      if (_scenarioHeader.hasMatch(line)) {
        endScenario();
        scenarioNo += 1;
        inScenario = true;
        scenarioLine = lineNo;
        continue;
      }
      if (_heading.hasMatch(line)) {
        endScenario();
        continue;
      }
      final m = _typeMarker.firstMatch(line);
      if (m == null) continue;
      if (!inScenario) {
        out.add('**Type** marker at line $lineNo sits outside any scenario');
        continue;
      }
      markers += 1;
      if (markers > 1) {
        out.add(
          'duplicate **Type** markers for the scenario at line $scenarioLine',
        );
        continue;
      }
      final kind = m.group(1)!.toLowerCase();
      if (!routingKinds.contains(kind)) {
        out.add(
          '**Type** marker at line $lineNo declares unknown kind "$kind" — '
          'expected one of ${routingKinds.join(', ')}',
        );
      }
    }
    endScenario();
    if (scenarioNo == 0) {
      out.add(
        'no acceptance scenarios — expected numbered Given/When/Then '
        'scenarios under the user stories',
      );
    }
  }

  /// Returns the declared contract row names (Layer Contracts bullets + Key
  /// Entities rows) for trace resolution.
  static List<String> _checkLayerContractsAndEntities(
    List<String> lines,
    List<String> out,
  ) {
    final declaredRows = <String>{};

    var inContracts = false;
    var contractBullets = 0;
    for (final line in lines) {
      if (_heading.hasMatch(line)) {
        inContracts = _layerContractsHeading.hasMatch(line);
        continue;
      }
      if (!inContracts) continue;
      final m = _contractBullet.firstMatch(line);
      if (m == null) continue;
      contractBullets += 1;
      declaredRows.add(m.group(1)!);
      for (final sig in m.group(2)!.split('`, `')) {
        if (!_signature.hasMatch(sig.trim())) {
          out.add(
            'Layer Contracts row "${m.group(1)}" declares malformed '
            'signature "$sig" — expected `name(Params) -> Return`',
          );
        }
      }
    }
    for (final required in requiredContractRows) {
      if (!declaredRows.contains(required)) {
        out.add(
          'Layer Contracts does not declare the required row "$required"',
        );
      }
    }
    if (contractBullets == 0) {
      out.add('Layer Contracts section declares no `Name`: `signature` rows');
    }

    var inEntities = false;
    var headerSeen = false;
    final entities = <String>{};
    for (final line in lines) {
      if (_heading.hasMatch(line)) {
        if (inEntities) break;
        inEntities = _keyEntitiesHeading.hasMatch(line);
        continue;
      }
      if (!inEntities || !line.trimLeft().startsWith('|')) continue;
      if (_entityHeaderRow.hasMatch(line)) {
        headerSeen = true;
        continue;
      }
      final cells = line
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      if (cells.isEmpty || cells.every(RegExp(r'^-+$').hasMatch)) continue;
      if (!headerSeen) {
        out.add(
          'Key Entities table has no `| Entity | Fields | Purpose |` header row',
        );
        headerSeen = true; // report once
      }
      entities.add(cells.first);
    }
    if (!inEntities || entities.isEmpty) {
      out.add(
        'Key Entities section missing — expected a 3-column '
        '(Entity | Fields | Purpose) table',
      );
    }
    for (final required in requiredEntities) {
      if (!entities.contains(required)) {
        out.add(
          'Key Entities does not declare the required entity "$required"',
        );
      }
    }
    return declaredRows.union(entities).toList();
  }

  static void _checkSections(List<String> lines, List<String> out) {
    // Section depth: a deeper heading (`###`) does not leave the `##`
    // section — `### Measurable Outcomes` stays inside Success Criteria.
    String? section;
    var sectionLevel = 0;
    var criteria = 0;
    var assumptions = 0;

    int level(String line) {
      final t = line.trimLeft();
      var i = 0;
      while (i < t.length && t[i] == '#') {
        i++;
      }
      return i;
    }

    void endSection() {
      if (section == 'criteria' && criteria == 0) {
        out.add('Success Criteria section carries no **SC-** entries');
      }
      if (section == 'assumptions' && assumptions == 0) {
        out.add('Assumptions section carries no bullets');
      }
    }

    for (final line in lines) {
      if (_heading.hasMatch(line)) {
        final headingLevel = level(line);
        if (section != null && headingLevel <= sectionLevel) endSection();
        if (section == null || headingLevel <= sectionLevel) {
          section = _successCriteriaHeading.hasMatch(line)
              ? 'criteria'
              : _assumptionsHeading.hasMatch(line)
              ? 'assumptions'
              : null;
          sectionLevel = headingLevel;
          continue;
        }
        continue;
      }
      if (section == 'criteria' && line.contains('**SC-')) criteria += 1;
      if (section == 'assumptions' && RegExp(r'^\s*[-*]\s').hasMatch(line)) {
        assumptions += 1;
      }
    }
    endSection();
    if (criteria == 0 && !lines.any(_successCriteriaHeading.hasMatch)) {
      out.add('Success Criteria section missing');
    }
    if (assumptions == 0 && !lines.any(_assumptionsHeading.hasMatch)) {
      out.add('Assumptions section missing');
    }
  }

  static void _checkTraces(
    List<String> lines,
    List<String> declaredRows,
    List<String> out,
  ) {
    String? currentFr;
    var block = StringBuffer();
    var tracesSeen = false;

    void endBlock() {
      if (currentFr == null) return;
      final text = block.toString();
      final mentioned = seamNames.where(text.contains).toList();
      final m = _tracesLine.firstMatch(text);
      if (m == null) {
        if (mentioned.isNotEmpty) {
          out.add(
            '$currentFr exercises the service seam (${mentioned.join(", ")}) '
            'but carries no traces: line',
          );
        }
      } else {
        for (final raw in m.group(1)!.split(',')) {
          final token = raw.trim().replaceAll('`', '');
          if (token.isEmpty) continue;
          // A trace may qualify a row's method (`Row.method`) — the row
          // part is what must be declared (the toolchain's disambiguation
          // rule for multi-method contract rows).
          final row = token.split('.').first;
          if (!declaredRows.contains(row)) {
            out.add(
              '$currentFr traces to undeclared row "$token" '
              '(dangling reference — declare it under Layer Contracts '
              'or Key Entities)',
            );
          }
        }
      }
      currentFr = null;
      block = StringBuffer();
      tracesSeen = false;
    }

    for (final line in lines) {
      final fr = _frId.firstMatch(line);
      if (_frBullet.hasMatch(line) && fr != null) {
        endBlock();
        currentFr = fr.group(1);
        tracesSeen = false;
      }
      if (_heading.hasMatch(line)) endBlock();
      if (currentFr != null) {
        if (!tracesSeen && _tracesLine.hasMatch(line)) tracesSeen = true;
        block.writeln(line);
      }
    }
    endBlock();
  }

  static void _checkSemanticFreeze(
    String blanked,
    List<String> topics,
    List<String> out,
  ) {
    final normalized = blanked
        .replaceAll('`', '')
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    for (final topic in topics) {
      if (!normalized.contains(topic.toLowerCase())) {
        out.add(
          'frozen normative topic "$topic" is no longer asserted '
          '(semantic drift — a grammar refit never redefines behavior)',
        );
      }
    }
  }
}
