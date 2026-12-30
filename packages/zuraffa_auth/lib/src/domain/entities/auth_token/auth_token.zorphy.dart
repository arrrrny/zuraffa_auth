// dart format width=80
part of 'auth_token.dart';

// ignore_for_file: type=lint
final class _ZorphyCopyWithSentinel {
  const _ZorphyCopyWithSentinel();
}

const Object _sentinel = _ZorphyCopyWithSentinel();
bool _zorphyCopyWithIdentical(Object? a, Object? b) {
  return identical(a, b);
}

final class AuthToken implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  const AuthToken.fromTrusted({
    required this.accessToken,
    this.refreshToken,
    required this.tokenType,
    this.expiresAt,
    this.scope,
  });

  final String accessToken;

  final String? refreshToken;

  final String tokenType;

  final int? expiresAt;

  final String? scope;

  static const AuthTokenLenses lenses = AuthTokenLenses();

  static const ZorphyValueDescriptor<AuthToken> descriptor =
      _AuthTokenDescriptor._();

  static const String accessTokenPointer = '/accessToken';

  static const String refreshTokenPointer = '/refreshToken';

  static const String tokenTypePointer = '/tokenType';

  static const String expiresAtPointer = '/expiresAt';

  static const String scopePointer = '/scope';

  AuthTokenCopyWith get copyWith => _AuthTokenCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthToken &&
        this.accessToken == other.accessToken &&
        this.refreshToken == other.refreshToken &&
        this.tokenType == other.tokenType &&
        this.expiresAt == other.expiresAt &&
        this.scope == other.scope;
  }

  @override
  int get hashCode =>
      Object.hashAll([accessToken, refreshToken, tokenType, expiresAt, scope]);

  @override
  String toString() =>
      'AuthToken(accessToken: ${accessToken}, refreshToken: ${refreshToken}, tokenType: ${tokenType}, expiresAt: ${expiresAt}, scope: ${scope})';

  static ZorphyBoundaryResult<AuthToken> fromWire(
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
      return BoundaryErr<AuthToken>(
        targetType: 'AuthToken',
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
          'accessToken',
          'refreshToken',
          'tokenType',
          'expiresAt',
          'scope',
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
    final Object? raw_accessToken = rawMap['accessToken'];
    final String? _accessToken = _boundaryAs<String>(
      raw_accessToken,
      accessTokenPointer,
      violations,
    );
    final Object? raw_refreshToken = rawMap['refreshToken'];
    String? _refreshToken;
    if (raw_refreshToken != null) {
      _refreshToken = _boundaryAs<String>(
        raw_refreshToken,
        refreshTokenPointer,
        violations,
      );
    }
    final Object? raw_tokenType = rawMap['tokenType'];
    final String? _tokenType = _boundaryAs<String>(
      raw_tokenType,
      tokenTypePointer,
      violations,
    );
    final Object? raw_expiresAt = rawMap['expiresAt'];
    int? _expiresAt;
    if (raw_expiresAt != null) {
      _expiresAt = _boundaryAs<int>(
        raw_expiresAt,
        expiresAtPointer,
        violations,
      );
    }
    final Object? raw_scope = rawMap['scope'];
    String? _scope;
    if (raw_scope != null) {
      _scope = _boundaryAs<String>(raw_scope, scopePointer, violations);
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<AuthToken>(
        targetType: 'AuthToken',
        violations: violations,
      );
    }
    return BoundaryOk<AuthToken>(
      AuthToken.fromTrusted(
        accessToken: _accessToken!,
        refreshToken: _refreshToken,
        tokenType: _tokenType!,
        expiresAt: _expiresAt,
        scope: _scope,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding AuthToken',
      );
    }
    final map = <String, Object?>{};
    map['accessToken'] = this.accessToken;
    final _refreshToken = this.refreshToken;
    if (_refreshToken != null) {
      map['refreshToken'] = _refreshToken;
    }
    map['tokenType'] = this.tokenType;
    final _expiresAt = this.expiresAt;
    if (_expiresAt != null) {
      map['expiresAt'] = _expiresAt;
    }
    final _scope = this.scope;
    if (_scope != null) {
      map['scope'] = _scope;
    }
    return map;
  }

  static ZorphyBoundaryResult<AuthToken> fromJson(Map<String, dynamic> json) {
    return AuthToken.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [AuthToken].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<AuthToken, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      accessTokenPointer => ZorphyLens<AuthToken, Object?>(
        path: accessTokenPointer,
        get: (root) => root.accessToken,
        set: (root, value) => root.copyWith(accessToken: value as String),
      ),
      refreshTokenPointer => ZorphyLens<AuthToken, Object?>(
        path: refreshTokenPointer,
        get: (root) => root.refreshToken,
        set: (root, value) => root.copyWith(refreshToken: value as String?),
      ),
      tokenTypePointer => ZorphyLens<AuthToken, Object?>(
        path: tokenTypePointer,
        get: (root) => root.tokenType,
        set: (root, value) => root.copyWith(tokenType: value as String),
      ),
      expiresAtPointer => ZorphyLens<AuthToken, Object?>(
        path: expiresAtPointer,
        get: (root) => root.expiresAt,
        set: (root, value) => root.copyWith(expiresAt: value as int?),
      ),
      scopePointer => ZorphyLens<AuthToken, Object?>(
        path: scopePointer,
        get: (root) => root.scope,
        set: (root, value) => root.copyWith(scope: value as String?),
      ),
      _ => null,
    };
  }
}

abstract interface class AuthTokenCopyWith {
  AuthToken call({
    String? accessToken,
    Object? refreshToken = _sentinel,
    String? tokenType,
    Object? expiresAt = _sentinel,
    Object? scope = _sentinel,
  });
}

final class _AuthTokenCopyWith implements AuthTokenCopyWith {
  const _AuthTokenCopyWith(this._value);

  final AuthToken _value;

  @override
  AuthToken call({
    Object? accessToken,
    Object? refreshToken = _sentinel,
    Object? tokenType,
    Object? expiresAt = _sentinel,
    Object? scope = _sentinel,
  }) {
    _value;
    return AuthToken.fromTrusted(
      accessToken: accessToken == null
          ? _value.accessToken
          : accessToken as String,
      refreshToken: _zorphyCopyWithIdentical(refreshToken, _sentinel)
          ? _value.refreshToken
          : refreshToken as String?,
      tokenType: tokenType == null ? _value.tokenType : tokenType as String,
      expiresAt: _zorphyCopyWithIdentical(expiresAt, _sentinel)
          ? _value.expiresAt
          : expiresAt as int?,
      scope: _zorphyCopyWithIdentical(scope, _sentinel)
          ? _value.scope
          : scope as String?,
    );
  }
}

class AuthTokenMockData {
  AuthTokenMockData._();

  static AuthToken single({int seed = 0, int depth = 0}) {
    return AuthToken.fromTrusted(
      accessToken: 'accesstoken-${seed}',
      refreshToken: 'refreshtoken-${seed}',
      tokenType: 'tokentype-${seed}',
      expiresAt: seed % 97 + 919,
      scope: 'scope-${seed}',
    );
  }

  static AuthToken? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<AuthToken> list({int count = 10}) {
    return List<AuthToken>.generate(count, (index) => single(seed: index));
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

/// Typed lenses over [AuthToken] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `AuthToken.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class AuthTokenLenses {
  const AuthTokenLenses();

  ZorphyLens<AuthToken, String> get accessToken =>
      const ZorphyLens<AuthToken, String>(
        path: AuthToken.accessTokenPointer,
        get: _getAccessToken,
        set: _setAccessToken,
      );

  static String _getAccessToken(AuthToken root) => root.accessToken;

  static AuthToken _setAccessToken(AuthToken root, String value) =>
      root.copyWith(accessToken: value);

  ZorphyLens<AuthToken, String?> get refreshToken =>
      const ZorphyLens<AuthToken, String?>(
        path: AuthToken.refreshTokenPointer,
        get: _getRefreshToken,
        set: _setRefreshToken,
      );

  static String? _getRefreshToken(AuthToken root) => root.refreshToken;

  static AuthToken _setRefreshToken(AuthToken root, String? value) =>
      root.copyWith(refreshToken: value);

  ZorphyLens<AuthToken, String> get tokenType =>
      const ZorphyLens<AuthToken, String>(
        path: AuthToken.tokenTypePointer,
        get: _getTokenType,
        set: _setTokenType,
      );

  static String _getTokenType(AuthToken root) => root.tokenType;

  static AuthToken _setTokenType(AuthToken root, String value) =>
      root.copyWith(tokenType: value);

  ZorphyLens<AuthToken, int?> get expiresAt =>
      const ZorphyLens<AuthToken, int?>(
        path: AuthToken.expiresAtPointer,
        get: _getExpiresAt,
        set: _setExpiresAt,
      );

  static int? _getExpiresAt(AuthToken root) => root.expiresAt;

  static AuthToken _setExpiresAt(AuthToken root, int? value) =>
      root.copyWith(expiresAt: value);

  ZorphyLens<AuthToken, String?> get scope =>
      const ZorphyLens<AuthToken, String?>(
        path: AuthToken.scopePointer,
        get: _getScope,
        set: _setScope,
      );

  static String? _getScope(AuthToken root) => root.scope;

  static AuthToken _setScope(AuthToken root, String? value) =>
      root.copyWith(scope: value);
}

/// Typed field descriptors over [AuthToken] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `AuthTokenFields.all`.
abstract final class AuthTokenFields {
  static const ZorphyField<AuthToken, String> accessToken =
      ZorphyField<AuthToken, String>(
        name: 'accessToken',
        jsonKey: 'accessToken',
        pointer: AuthToken.accessTokenPointer,
        get: _getAccessToken,
        set: _setAccessToken,
      );

  static const ZorphyField<AuthToken, String?> refreshToken =
      ZorphyField<AuthToken, String?>(
        name: 'refreshToken',
        jsonKey: 'refreshToken',
        pointer: AuthToken.refreshTokenPointer,
        get: _getRefreshToken,
        set: _setRefreshToken,
      );

  static const ZorphyField<AuthToken, String> tokenType =
      ZorphyField<AuthToken, String>(
        name: 'tokenType',
        jsonKey: 'tokenType',
        pointer: AuthToken.tokenTypePointer,
        get: _getTokenType,
        set: _setTokenType,
      );

  static const ZorphyField<AuthToken, int?> expiresAt =
      ZorphyField<AuthToken, int?>(
        name: 'expiresAt',
        jsonKey: 'expiresAt',
        pointer: AuthToken.expiresAtPointer,
        get: _getExpiresAt,
        set: _setExpiresAt,
      );

  static const ZorphyField<AuthToken, String?> scope =
      ZorphyField<AuthToken, String?>(
        name: 'scope',
        jsonKey: 'scope',
        pointer: AuthToken.scopePointer,
        get: _getScope,
        set: _setScope,
      );

  static final List<ZorphyField<AuthToken, Object?>> all = List.unmodifiable([
    accessToken.asObject,
    refreshToken.asObject,
    tokenType.asObject,
    expiresAt.asObject,
    scope.asObject,
  ]);

  static String _getAccessToken(AuthToken root) => root.accessToken;

  static AuthToken _setAccessToken(AuthToken root, String value) =>
      root.copyWith(accessToken: value);

  static String? _getRefreshToken(AuthToken root) => root.refreshToken;

  static AuthToken _setRefreshToken(AuthToken root, String? value) =>
      root.copyWith(refreshToken: value);

  static String _getTokenType(AuthToken root) => root.tokenType;

  static AuthToken _setTokenType(AuthToken root, String value) =>
      root.copyWith(tokenType: value);

  static int? _getExpiresAt(AuthToken root) => root.expiresAt;

  static AuthToken _setExpiresAt(AuthToken root, int? value) =>
      root.copyWith(expiresAt: value);

  static String? _getScope(AuthToken root) => root.scope;

  static AuthToken _setScope(AuthToken root, String? value) =>
      root.copyWith(scope: value);
}

/// The reflection-free value descriptor for [AuthToken] (arrrrny/zorphy#1167).
final class _AuthTokenDescriptor implements ZorphyValueDescriptor<AuthToken> {
  const _AuthTokenDescriptor._();

  String get typeName {
    return 'AuthToken';
  }

  List<Field<AuthToken, Object?>> get fields {
    return [
      Field<AuthToken, Object?>(
        'accessToken',
        (entity) => entity.accessToken,
        (entity, value) => entity.copyWith(accessToken: value as String),
      ),
      Field<AuthToken, Object?>(
        'refreshToken',
        (entity) => entity.refreshToken,
        (entity, value) => entity.copyWith(refreshToken: value as String?),
      ),
      Field<AuthToken, Object?>(
        'tokenType',
        (entity) => entity.tokenType,
        (entity, value) => entity.copyWith(tokenType: value as String),
      ),
      Field<AuthToken, Object?>(
        'expiresAt',
        (entity) => entity.expiresAt,
        (entity, value) => entity.copyWith(expiresAt: value as int?),
      ),
      Field<AuthToken, Object?>(
        'scope',
        (entity) => entity.scope,
        (entity, value) => entity.copyWith(scope: value as String?),
      ),
    ];
  }

  Map<String, Object?> toWire(AuthToken entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<AuthToken> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return AuthToken.fromWire(raw, mode: mode);
  }

  Field<AuthToken, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}
