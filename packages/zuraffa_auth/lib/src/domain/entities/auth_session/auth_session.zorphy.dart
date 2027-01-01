// dart format width=80
part of 'auth_session.dart';

// ignore_for_file: type=lint
final class AuthSession
    implements ZorphyEntityBase<String>, ZorphyBoundedWireEncodable {
  const AuthSession.fromTrusted({
    required this.id,
    required this.identity,
    required this.token,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  final AuthIdentity identity;

  final AuthToken token;

  final int createdAt;

  final int updatedAt;

  static const AuthSessionLenses lenses = AuthSessionLenses();

  static const ZorphySingleKeyDescriptor<AuthSession> descriptor =
      _AuthSessionDescriptor._();

  static const String idPointer = '/id';

  static const String identityPointer = '/identity';

  static const String tokenPointer = '/token';

  static const String createdAtPointer = '/createdAt';

  static const String updatedAtPointer = '/updatedAt';

  AuthSessionCopyWith get copyWith => _AuthSessionCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthSession &&
        this.id == other.id &&
        this.identity == other.identity &&
        this.token == other.token &&
        this.createdAt == other.createdAt &&
        this.updatedAt == other.updatedAt;
  }

  @override
  int get hashCode =>
      Object.hashAll([id, identity, token, createdAt, updatedAt]);

  @override
  String toString() =>
      'AuthSession(id: ${id}, identity: ${identity}, token: ${token}, createdAt: ${createdAt}, updatedAt: ${updatedAt})';

  String get principalKey => id;

  static ZorphyBoundaryResult<AuthSession> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
    int depth = 0,
    int maxDepth = 64,
  }) {
    final violations = <FieldViolation>[];
    var rawMap = raw;
    final persistedVersion = rawMap['schemaVersion'] ?? 1;
    if (persistedVersion is! int) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion > 1) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int <= 1',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion < 1) {
      rawMap = rawMap;
    }
    if (rawMap.containsKey('schemaVersion')) {
      rawMap = Map<String, Object?>.of(rawMap)..remove('schemaVersion');
    }
    if (depth > maxDepth) {
      return BoundaryErr<AuthSession>(
        targetType: 'AuthSession',
        violations: <FieldViolation>[
          FieldViolation(
            path: '',
            expected: 'depth <= $maxDepth',
            actual: 'depth $depth',
            code: 'max_depth_exceeded',
          ),
        ],
      );
    }
    if (mode == ZorphyWireMode.strict) {
      for (final key in rawMap.keys) {
        if (!<String>{
          'id',
          'identity',
          'token',
          'createdAt',
          'updatedAt',
        }.contains(key)) {
          violations.add(
            FieldViolation(
              path: '/${ZorphyPatchWire.pointerToken(key)}',
              expected: 'a declared field',
              actual: 'unknown key',
              code: 'unknown_field',
            ),
          );
        }
      }
    }
    final Object? raw_id = rawMap['id'];
    final String? _id = _boundaryAs<String>(raw_id, idPointer, violations);
    final Object? raw_identity = rawMap['identity'];
    AuthIdentity? _identity;
    final map_identity = _boundaryObject(
      raw_identity,
      identityPointer,
      violations,
    );
    if (map_identity != null) {
      AuthIdentity.fromWire(
        map_identity,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _identity = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, identityPointer),
        ),
      );
    }
    final Object? raw_token = rawMap['token'];
    AuthToken? _token;
    final map_token = _boundaryObject(raw_token, tokenPointer, violations);
    if (map_token != null) {
      AuthToken.fromWire(
        map_token,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _token = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, tokenPointer)),
      );
    }
    final Object? raw_createdAt = rawMap['createdAt'];
    final int? _createdAt = _boundaryAs<int>(
      raw_createdAt,
      createdAtPointer,
      violations,
    );
    final Object? raw_updatedAt = rawMap['updatedAt'];
    final int? _updatedAt = _boundaryAs<int>(
      raw_updatedAt,
      updatedAtPointer,
      violations,
    );
    if (violations.isNotEmpty) {
      return BoundaryErr<AuthSession>(
        targetType: 'AuthSession',
        violations: violations,
      );
    }
    return BoundaryOk<AuthSession>(
      AuthSession.fromTrusted(
        id: _id!,
        identity: _identity!,
        token: _token!,
        createdAt: _createdAt!,
        updatedAt: _updatedAt!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding AuthSession',
      );
    }
    final map = <String, Object?>{};
    map['id'] = this.id;
    map['identity'] = this.identity.toWire(
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    map['token'] = this.token.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['createdAt'] = this.createdAt;
    map['updatedAt'] = this.updatedAt;
    return map;
  }

  static ZorphyBoundaryResult<AuthSession> fromJson(Map<String, dynamic> json) {
    return AuthSession.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [AuthSession].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<AuthSession, Object?>? resolvePath(String pointer) {
    final separator = pointer.indexOf('/', 1);
    if (separator > 0) {
      final remainder = pointer.substring(separator);
      if (pointer.startsWith('/identity/')) {
        final nested = AuthIdentity.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<AuthSession, AuthIdentity>(
          path: identityPointer,
          get: (root) => root.identity,
          set: (root, value) => root.copyWith(identity: value),
        ).then(nested);
      }
      if (pointer.startsWith('/token/')) {
        final nested = AuthToken.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<AuthSession, AuthToken>(
          path: tokenPointer,
          get: (root) => root.token,
          set: (root, value) => root.copyWith(token: value),
        ).then(nested);
      }
    }
    return switch (pointer) {
      idPointer => ZorphyLens<AuthSession, Object?>(
        path: idPointer,
        get: (root) => root.id,
        set: (root, value) => root.copyWith(id: value as String),
      ),
      identityPointer => ZorphyLens<AuthSession, Object?>(
        path: identityPointer,
        get: (root) => root.identity,
        set: (root, value) => root.copyWith(identity: value as AuthIdentity),
      ),
      tokenPointer => ZorphyLens<AuthSession, Object?>(
        path: tokenPointer,
        get: (root) => root.token,
        set: (root, value) => root.copyWith(token: value as AuthToken),
      ),
      createdAtPointer => ZorphyLens<AuthSession, Object?>(
        path: createdAtPointer,
        get: (root) => root.createdAt,
        set: (root, value) => root.copyWith(createdAt: value as int),
      ),
      updatedAtPointer => ZorphyLens<AuthSession, Object?>(
        path: updatedAtPointer,
        get: (root) => root.updatedAt,
        set: (root, value) => root.copyWith(updatedAt: value as int),
      ),
      _ => null,
    };
  }
}

abstract interface class AuthSessionCopyWith {
  AuthSession call({
    String? id,
    AuthIdentity? identity,
    AuthToken? token,
    int? createdAt,
    int? updatedAt,
  });
}

final class _AuthSessionCopyWith implements AuthSessionCopyWith {
  const _AuthSessionCopyWith(this._value);

  final AuthSession _value;

  @override
  AuthSession call({
    Object? id,
    Object? identity,
    Object? token,
    Object? createdAt,
    Object? updatedAt,
  }) {
    _value;
    return AuthSession.fromTrusted(
      id: id == null ? _value.id : id as String,
      identity: identity == null ? _value.identity : identity as AuthIdentity,
      token: token == null ? _value.token : token as AuthToken,
      createdAt: createdAt == null ? _value.createdAt : createdAt as int,
      updatedAt: updatedAt == null ? _value.updatedAt : updatedAt as int,
    );
  }
}

final class AuthSessionPatch implements ZorphyPatch<AuthSession> {
  AuthSessionPatch({
    PatchValue<String> id = const PatchValue.unchanged(),
    PatchValue<AuthIdentity> identity = const PatchValue.unchanged(),
    PatchValue<AuthToken> token = const PatchValue.unchanged(),
    PatchValue<int> createdAt = const PatchValue.unchanged(),
    PatchValue<int> updatedAt = const PatchValue.unchanged(),
  }) : id = id,
       identity = identity,
       token = token,
       createdAt = createdAt,
       updatedAt = updatedAt;

  final PatchValue<String> id;

  final PatchValue<AuthIdentity> identity;

  final PatchValue<AuthToken> token;

  final PatchValue<int> createdAt;

  final PatchValue<int> updatedAt;

  AuthSessionPatch withId(String value) {
    return AuthSessionPatch(
      id: PatchValue.set(value),
      identity: this.identity,
      token: this.token,
      createdAt: this.createdAt,
      updatedAt: this.updatedAt,
    );
  }

  AuthSessionPatch withIdentity(AuthIdentity value) {
    return AuthSessionPatch(
      id: this.id,
      identity: PatchValue.set(value),
      token: this.token,
      createdAt: this.createdAt,
      updatedAt: this.updatedAt,
    );
  }

  AuthSessionPatch withToken(AuthToken value) {
    return AuthSessionPatch(
      id: this.id,
      identity: this.identity,
      token: PatchValue.set(value),
      createdAt: this.createdAt,
      updatedAt: this.updatedAt,
    );
  }

  AuthSessionPatch withCreatedAt(int value) {
    return AuthSessionPatch(
      id: this.id,
      identity: this.identity,
      token: this.token,
      createdAt: PatchValue.set(value),
      updatedAt: this.updatedAt,
    );
  }

  AuthSessionPatch withUpdatedAt(int value) {
    return AuthSessionPatch(
      id: this.id,
      identity: this.identity,
      token: this.token,
      createdAt: this.createdAt,
      updatedAt: PatchValue.set(value),
    );
  }

  @override
  bool get isEmpty {
    return id.isUnchanged &&
        identity.isUnchanged &&
        token.isUnchanged &&
        createdAt.isUnchanged &&
        updatedAt.isUnchanged;
  }

  @override
  bool get isNotEmpty {
    return !isEmpty;
  }

  @override
  Set<String> get changedPaths {
    final paths = <String>{};
    for (final pointer in this.id.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? AuthSession.idPointer
            : '${AuthSession.idPointer}$pointer',
      );
    }
    for (final pointer in this.identity.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? AuthSession.identityPointer
            : '${AuthSession.identityPointer}$pointer',
      );
    }
    for (final pointer in this.token.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? AuthSession.tokenPointer
            : '${AuthSession.tokenPointer}$pointer',
      );
    }
    for (final pointer in this.createdAt.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? AuthSession.createdAtPointer
            : '${AuthSession.createdAtPointer}$pointer',
      );
    }
    for (final pointer in this.updatedAt.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? AuthSession.updatedAtPointer
            : '${AuthSession.updatedAtPointer}$pointer',
      );
    }
    return paths;
  }

  @override
  AuthSession apply(covariant AuthSession target) {
    if (isEmpty) return target;
    return target.copyWith(
      id: this.id.isUnchanged ? target.id : this.id.valueOrNull,
      identity: this.identity.isUnchanged
          ? target.identity
          : this.identity.valueOrNull,
      token: this.token.isUnchanged ? target.token : this.token.valueOrNull,
      createdAt: this.createdAt.isUnchanged
          ? target.createdAt
          : this.createdAt.valueOrNull,
      updatedAt: this.updatedAt.isUnchanged
          ? target.updatedAt
          : this.updatedAt.valueOrNull,
    );
  }

  @override
  AuthSessionPatch compose(ZorphyPatch<AuthSession> next) {
    if (next.isEmpty) return this;
    if (next is! AuthSessionPatch) {
      throw ArgumentError.value(
        next,
        'next',
        'AuthSessionPatch cannot compose ${next.runtimeType}',
      );
    }
    if (isEmpty) return next;
    return AuthSessionPatch(
      id: next.id.isUnchanged ? this.id : next.id,
      identity: next.identity.isUnchanged ? this.identity : next.identity,
      token: next.token.isUnchanged ? this.token : next.token,
      createdAt: next.createdAt.isUnchanged ? this.createdAt : next.createdAt,
      updatedAt: next.updatedAt.isUnchanged ? this.updatedAt : next.updatedAt,
    );
  }

  @override
  AuthSessionPatch invert(AuthSession before) {
    return AuthSessionPatch(
      id: this.id.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.id),
      identity: this.identity.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.identity),
      token: this.token.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.token),
      createdAt: this.createdAt.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.createdAt),
      updatedAt: this.updatedAt.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.updatedAt),
    );
  }

  @override
  Map<String, Object?> toWire() {
    final wire = <String, Object?>{};
    if (this.id.isSet) wire['id'] = this.id.valueOrNull;
    if (this.identity.isSet)
      wire['identity'] = this.identity.valueOrNull?.toWire();
    if (this.token.isSet) wire['token'] = this.token.valueOrNull?.toWire();
    if (this.createdAt.isSet) wire['createdAt'] = this.createdAt.valueOrNull;
    if (this.updatedAt.isSet) wire['updatedAt'] = this.updatedAt.valueOrNull;
    return wire;
  }

  Map<String, Object?> toEnvelope({Object? principalKey}) {
    return <String, Object?>{
      'entityType': 'AuthSession',
      'patchKind': 'AuthSession',
      'principalKey': principalKey,
      'ops': toWire(),
    };
  }

  static AuthSessionPatch diff(AuthSession previous, AuthSession next) {
    if (identical(previous, next)) return AuthSessionPatch();
    final patch_id = previous.id != next.id
        ? PatchValue<String>.set(next.id)
        : const PatchValue<String>.unchanged();
    final patch_identity = previous.identity != next.identity
        ? PatchValue<AuthIdentity>.set(next.identity)
        : const PatchValue<AuthIdentity>.unchanged();
    final patch_token = previous.token != next.token
        ? PatchValue<AuthToken>.set(next.token)
        : const PatchValue<AuthToken>.unchanged();
    final patch_createdAt = previous.createdAt != next.createdAt
        ? PatchValue<int>.set(next.createdAt)
        : const PatchValue<int>.unchanged();
    final patch_updatedAt = previous.updatedAt != next.updatedAt
        ? PatchValue<int>.set(next.updatedAt)
        : const PatchValue<int>.unchanged();
    return AuthSessionPatch(
      id: patch_id,
      identity: patch_identity,
      token: patch_token,
      createdAt: patch_createdAt,
      updatedAt: patch_updatedAt,
    );
  }

  static ZorphyBoundaryResult<AuthSessionPatch> fromWire(
    Map<String, Object?> raw,
  ) {
    final violations = <FieldViolation>[];
    final ops = ZorphyPatchWire.opsOf(raw, '', violations);
    final prefix = ZorphyPatchWire.opsPathOf(raw);
    PatchValue<String>? idValue;
    if (ops != null && ops.containsKey('id')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['id'],
        '$prefix/id',
        violations,
      );
      idValue = (() {
        final idDecoded = ZorphyPatchWire.as<String>(
          rawValue,
          '$prefix/id',
          violations,
        );
        return idDecoded == null ? null : PatchValue<String>.set(idDecoded);
      })();
    }
    PatchValue<AuthIdentity>? identityValue;
    if (ops != null && ops.containsKey('identity')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['identity'],
        '$prefix/identity',
        violations,
      );
      identityValue = (() {
        final identityDecoded = (() {
          final map = ZorphyPatchWire.asObject(
            rawValue,
            '$prefix/identity',
            violations,
          );
          return map == null
              ? null
              : AuthIdentity.fromWire(map).fold<AuthIdentity?>(
                  (decoded) => decoded,
                  (error) {
                    violations.addAll(
                      ZorphyPatchWire.prefix(
                        error.violations,
                        '$prefix/identity',
                      ),
                    );
                    return null;
                  },
                );
        })();
        return identityDecoded == null
            ? null
            : PatchValue<AuthIdentity>.set(identityDecoded);
      })();
    }
    PatchValue<AuthToken>? tokenValue;
    if (ops != null && ops.containsKey('token')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['token'],
        '$prefix/token',
        violations,
      );
      tokenValue = (() {
        final tokenDecoded = (() {
          final map = ZorphyPatchWire.asObject(
            rawValue,
            '$prefix/token',
            violations,
          );
          return map == null
              ? null
              : AuthToken.fromWire(map).fold<AuthToken?>((decoded) => decoded, (
                  error,
                ) {
                  violations.addAll(
                    ZorphyPatchWire.prefix(error.violations, '$prefix/token'),
                  );
                  return null;
                });
        })();
        return tokenDecoded == null
            ? null
            : PatchValue<AuthToken>.set(tokenDecoded);
      })();
    }
    PatchValue<int>? createdAtValue;
    if (ops != null && ops.containsKey('createdAt')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['createdAt'],
        '$prefix/createdAt',
        violations,
      );
      createdAtValue = (() {
        final createdAtDecoded = ZorphyPatchWire.as<int>(
          rawValue,
          '$prefix/createdAt',
          violations,
        );
        return createdAtDecoded == null
            ? null
            : PatchValue<int>.set(createdAtDecoded);
      })();
    }
    PatchValue<int>? updatedAtValue;
    if (ops != null && ops.containsKey('updatedAt')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['updatedAt'],
        '$prefix/updatedAt',
        violations,
      );
      updatedAtValue = (() {
        final updatedAtDecoded = ZorphyPatchWire.as<int>(
          rawValue,
          '$prefix/updatedAt',
          violations,
        );
        return updatedAtDecoded == null
            ? null
            : PatchValue<int>.set(updatedAtDecoded);
      })();
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<AuthSessionPatch>(
        targetType: 'AuthSessionPatch',
        violations: violations,
      );
    }
    return BoundaryOk<AuthSessionPatch>(
      AuthSessionPatch(
        id: idValue ?? const PatchValue<String>.unchanged(),
        identity: identityValue ?? const PatchValue<AuthIdentity>.unchanged(),
        token: tokenValue ?? const PatchValue<AuthToken>.unchanged(),
        createdAt: createdAtValue ?? const PatchValue<int>.unchanged(),
        updatedAt: updatedAtValue ?? const PatchValue<int>.unchanged(),
      ),
    );
  }
}

class AuthSessionMockData {
  AuthSessionMockData._();

  static AuthSession single({int seed = 0, int depth = 0}) {
    if (depth > 8) {
      throw UnsupportedError(
        'AuthSessionMockData cannot seed a cyclic contract graph: the nested chain is deeper than 8 levels',
      );
    }
    return AuthSession.fromTrusted(
      id: 'id-${seed}',
      identity: AuthIdentityMockData.single(seed: seed, depth: depth + 1),
      token: AuthTokenMockData.single(seed: seed, depth: depth + 1),
      createdAt: seed % 97 + 299,
      updatedAt: seed % 97 + 334,
    );
  }

  static AuthSession? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<AuthSession> list({int count = 10}) {
    return List<AuthSession>.generate(count, (index) => single(seed: index));
  }

  static AuthSessionPatch samplePatch() {
    var patch = AuthSessionPatch();
    patch = patch.withId('id-${0}');
    patch = patch.withCreatedAt(0 % 97 + 299);
    patch = patch.withUpdatedAt(0 % 97 + 334);
    return patch;
  }
}

class AuthSessionWireFixtures {
  AuthSessionWireFixtures._();

  static Map<String, Object?> validMap({int seed = 0}) {
    return AuthSessionMockData.single(seed: seed).toWire();
  }

  static List<Map<String, Object?>> corruptMaps() {
    final base = validMap();
    final maps = <Map<String, Object?>>[];
    maps.add(Map<String, Object?>.of(base)..remove('id'));
    maps.add(Map<String, Object?>.of(base)..['id'] = 12345);
    maps.add(Map<String, Object?>.of(base)..remove('identity'));
    maps.add(Map<String, Object?>.of(base)..remove('token'));
    maps.add(Map<String, Object?>.of(base)..remove('createdAt'));
    maps.add(Map<String, Object?>.of(base)..['createdAt'] = 'not-an-int');
    maps.add(Map<String, Object?>.of(base)..remove('updatedAt'));
    maps.add(Map<String, Object?>.of(base)..['updatedAt'] = 'not-an-int');
    return maps;
  }
}

String _boundaryDescribe(Object? value) {
  if (value == null) {
    return 'null';
  }
  final text = value.toString();
  final clipped = text.length > 60 ? '${text.substring(0, 60)}…' : text;
  return '${value.runtimeType} ("$clipped")';
}

List<FieldViolation> _boundaryPrefix(
  List<FieldViolation> violations,
  String path,
) {
  return violations
      .map(
        (violation) => FieldViolation(
          path: path + violation.path,
          expected: violation.expected,
          actual: violation.actual,
          code: violation.code,
        ),
      )
      .toList();
}

T? _boundaryAs<T>(Object? value, String path, List<FieldViolation> violations) {
  if (value is T) {
    return value;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: '$T',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

Map<String, Object?>? _boundaryObject(
  Object? value,
  String path,
  List<FieldViolation> violations,
) {
  if (value is Map<String, Object?>) {
    return value;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: 'Map<String, Object?>',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

/// Typed lenses over [AuthSession] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `AuthSession.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class AuthSessionLenses {
  const AuthSessionLenses();

  ZorphyLens<AuthSession, String> get id =>
      const ZorphyLens<AuthSession, String>(
        path: AuthSession.idPointer,
        get: _getId,
        set: _setId,
      );

  static String _getId(AuthSession root) => root.id;

  static AuthSession _setId(AuthSession root, String value) =>
      root.copyWith(id: value);

  ZorphyLens<AuthSession, AuthIdentity> get identity =>
      const ZorphyLens<AuthSession, AuthIdentity>(
        path: AuthSession.identityPointer,
        get: _getIdentity,
        set: _setIdentity,
      );

  static AuthIdentity _getIdentity(AuthSession root) => root.identity;

  static AuthSession _setIdentity(AuthSession root, AuthIdentity value) =>
      root.copyWith(identity: value);

  ZorphyLens<AuthSession, AuthToken> get token =>
      const ZorphyLens<AuthSession, AuthToken>(
        path: AuthSession.tokenPointer,
        get: _getToken,
        set: _setToken,
      );

  static AuthToken _getToken(AuthSession root) => root.token;

  static AuthSession _setToken(AuthSession root, AuthToken value) =>
      root.copyWith(token: value);

  ZorphyLens<AuthSession, int> get createdAt =>
      const ZorphyLens<AuthSession, int>(
        path: AuthSession.createdAtPointer,
        get: _getCreatedAt,
        set: _setCreatedAt,
      );

  static int _getCreatedAt(AuthSession root) => root.createdAt;

  static AuthSession _setCreatedAt(AuthSession root, int value) =>
      root.copyWith(createdAt: value);

  ZorphyLens<AuthSession, int> get updatedAt =>
      const ZorphyLens<AuthSession, int>(
        path: AuthSession.updatedAtPointer,
        get: _getUpdatedAt,
        set: _setUpdatedAt,
      );

  static int _getUpdatedAt(AuthSession root) => root.updatedAt;

  static AuthSession _setUpdatedAt(AuthSession root, int value) =>
      root.copyWith(updatedAt: value);
}

/// Typed field descriptors over [AuthSession] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `AuthSessionFields.all`.
abstract final class AuthSessionFields {
  static const ZorphyField<AuthSession, String> id =
      ZorphyField<AuthSession, String>(
        name: 'id',
        jsonKey: 'id',
        pointer: AuthSession.idPointer,
        get: _getId,
        set: _setId,
      );

  static const ZorphyField<AuthSession, AuthIdentity> identity =
      ZorphyField<AuthSession, AuthIdentity>(
        name: 'identity',
        jsonKey: 'identity',
        pointer: AuthSession.identityPointer,
        get: _getIdentity,
        set: _setIdentity,
      );

  static const ZorphyField<AuthSession, AuthToken> token =
      ZorphyField<AuthSession, AuthToken>(
        name: 'token',
        jsonKey: 'token',
        pointer: AuthSession.tokenPointer,
        get: _getToken,
        set: _setToken,
      );

  static const ZorphyField<AuthSession, int> createdAt =
      ZorphyField<AuthSession, int>(
        name: 'createdAt',
        jsonKey: 'createdAt',
        pointer: AuthSession.createdAtPointer,
        get: _getCreatedAt,
        set: _setCreatedAt,
      );

  static const ZorphyField<AuthSession, int> updatedAt =
      ZorphyField<AuthSession, int>(
        name: 'updatedAt',
        jsonKey: 'updatedAt',
        pointer: AuthSession.updatedAtPointer,
        get: _getUpdatedAt,
        set: _setUpdatedAt,
      );

  static final List<ZorphyField<AuthSession, Object?>> all = List.unmodifiable([
    id.asObject,
    identity.asObject,
    token.asObject,
    createdAt.asObject,
    updatedAt.asObject,
  ]);

  static String _getId(AuthSession root) => root.id;

  static AuthSession _setId(AuthSession root, String value) =>
      root.copyWith(id: value);

  static AuthIdentity _getIdentity(AuthSession root) => root.identity;

  static AuthSession _setIdentity(AuthSession root, AuthIdentity value) =>
      root.copyWith(identity: value);

  static AuthToken _getToken(AuthSession root) => root.token;

  static AuthSession _setToken(AuthSession root, AuthToken value) =>
      root.copyWith(token: value);

  static int _getCreatedAt(AuthSession root) => root.createdAt;

  static AuthSession _setCreatedAt(AuthSession root, int value) =>
      root.copyWith(createdAt: value);

  static int _getUpdatedAt(AuthSession root) => root.updatedAt;

  static AuthSession _setUpdatedAt(AuthSession root, int value) =>
      root.copyWith(updatedAt: value);
}

/// The reflection-free descriptor for [AuthSession] (issue #251).
final class _AuthSessionDescriptor
    implements
        ZorphySingleKeyDescriptor<AuthSession>,
        ZorphyPatchWireDecodable<AuthSession>,
        ZorphyKeyMapDigestible<AuthSession>,
        ZorphySingleKeyDigestible<AuthSession> {
  const _AuthSessionDescriptor._();

  String get typeName {
    return 'AuthSession';
  }

  int get schemaVersion {
    return 1;
  }

  Map<String, Object?> Function(Map<String, Object?> raw, int fromVersion)?
  get migrateWire {
    return null;
  }

  List<Field<AuthSession, Object?>> get principalKeyFields {
    return [
      Field<AuthSession, Object?>(
        'id',
        (entity) => entity.id,
        (entity, value) => entity.copyWith(id: value as String),
      ),
    ];
  }

  Field<AuthSession, Object?> get principalKeyField {
    return principalKeyFields.single;
  }

  Map<String, Object?> encodeKey(AuthSession entity) {
    return <String, Object?>{'id': entity.id};
  }

  ZorphyBoundaryResult<void> validateKey(AuthSession entity) {
    final violations = <FieldViolation>[];
    if (violations.isEmpty) return const BoundaryOk<void>(null);
    return BoundaryErr<void>(
      targetType: 'AuthSession',
      violations: List<FieldViolation>.unmodifiable(violations),
    );
  }

  String keyDigest(AuthSession entity) {
    return _keySegment('id', entity.id);
  }

  static String _keySegment(String field, Object? value) {
    final text = value == null ? '' : value.toString();
    final tag = value == null ? '~' : '=';
    return '${field.length}:$field^@$tag${text.length}:$text|';
  }

  String keyDigestOf(Object key) {
    if (key is! String) {
      throw ArgumentError.value(key, 'id', 'expected String');
    }
    return _keySegment('id', key);
  }

  Object? keyComponent(AuthSession entity, String field) {
    switch (field) {
      case 'id':
        return entity.id;
    }
    return null;
  }

  ZorphyBoundaryResult<String> decodeKey(Map<String, Object?> key) {
    final violations = <FieldViolation>[];
    final c0 = key['id'];
    if (c0 is! String) {
      violations.add(
        FieldViolation(
          path: AuthSession.idPointer,
          expected: 'String',
          actual: c0 == null ? 'null' : c0.runtimeType.toString(),
          code: c0 == null ? 'missing_principal_key' : 'invalid_principal_key',
        ),
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr(
        targetType: 'AuthSession',
        violations: List<FieldViolation>.unmodifiable(violations),
      );
    }
    return BoundaryOk(c0 as String);
  }

  List<Field<AuthSession, Object?>> get fields {
    return [
      Field<AuthSession, Object?>(
        'id',
        (entity) => entity.id,
        (entity, value) => entity.copyWith(id: value as String),
      ),
      Field<AuthSession, Object?>(
        'identity',
        (entity) => entity.identity,
        (entity, value) => entity.copyWith(identity: value as AuthIdentity),
      ),
      Field<AuthSession, Object?>(
        'token',
        (entity) => entity.token,
        (entity, value) => entity.copyWith(token: value as AuthToken),
      ),
      Field<AuthSession, Object?>(
        'createdAt',
        (entity) => entity.createdAt,
        (entity, value) => entity.copyWith(createdAt: value as int),
      ),
      Field<AuthSession, Object?>(
        'updatedAt',
        (entity) => entity.updatedAt,
        (entity, value) => entity.copyWith(updatedAt: value as int),
      ),
    ];
  }

  List<ZorphyIndex<AuthSession>> get indexes {
    return const <ZorphyIndex<AuthSession>>[];
  }

  ZorphyPatch<AuthSession> diff(AuthSession previous, AuthSession next) {
    return AuthSessionPatch.diff(previous, next);
  }

  AuthSession applyPatch(AuthSession entity, ZorphyPatch<AuthSession> patch) {
    return patch.apply(entity);
  }

  Map<String, Object?> toWire(AuthSession entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<AuthSession> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return AuthSession.fromWire(raw, mode: mode);
  }

  ZorphyBoundaryResult<ZorphyPatch<AuthSession>> patchFromWire(
    Map<String, Object?> raw,
  ) {
    return AuthSessionPatch.fromWire(
      raw,
    ).fold<ZorphyBoundaryResult<ZorphyPatch<AuthSession>>>(
      (value) => BoundaryOk<ZorphyPatch<AuthSession>>(value),
      (error) => BoundaryErr<ZorphyPatch<AuthSession>>(
        targetType: error.targetType,
        violations: error.violations,
      ),
    );
  }

  ZorphyBoundaryResult<String> keyDigestFromMap(Map<String, Object?> key) {
    final decoded = decodeKey(key);
    return decoded.fold<ZorphyBoundaryResult<String>>(
      (value) => BoundaryOk<String>(_keySegment('id', value)),
      (error) => BoundaryErr<String>(
        targetType: error.targetType,
        violations: error.violations,
      ),
    );
  }

  Object principalKeyOf(AuthSession entity) {
    return entity.id;
  }

  Field<AuthSession, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }

  Set<String> conflictingPaths(
    ZorphyPatch<AuthSession> a,
    ZorphyPatch<AuthSession> b,
  ) {
    final mine = a.toWire().keys.toSet();
    final theirs = b.toWire().keys.toSet();
    return <String>{for (final key in mine.intersection(theirs)) '/$key'};
  }

  ZorphyPatch<AuthSession> composePatches(
    ZorphyPatch<AuthSession> base,
    ZorphyPatch<AuthSession> next,
  ) {
    return base.compose(next);
  }
}
