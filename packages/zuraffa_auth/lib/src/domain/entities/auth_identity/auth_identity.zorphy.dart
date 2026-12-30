// dart format width=80
part of 'auth_identity.dart';

// ignore_for_file: type=lint
final class _ZorphyCopyWithSentinel {
  const _ZorphyCopyWithSentinel();
}

const Object _sentinel = _ZorphyCopyWithSentinel();
bool _zorphyCopyWithIdentical(Object? a, Object? b) {
  return identical(a, b);
}

final class AuthIdentity
    implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  const AuthIdentity.fromTrusted({
    required this.id,
    required this.provider,
    required this.displayName,
    this.email,
    required this.subject,
  });

  final String id;

  final AuthProviderKind provider;

  final String displayName;

  final String? email;

  final String subject;

  static const AuthIdentityLenses lenses = AuthIdentityLenses();

  static const ZorphyValueDescriptor<AuthIdentity> descriptor =
      _AuthIdentityDescriptor._();

  static const String idPointer = '/id';

  static const String providerPointer = '/provider';

  static const String displayNamePointer = '/displayName';

  static const String emailPointer = '/email';

  static const String subjectPointer = '/subject';

  AuthIdentityCopyWith get copyWith => _AuthIdentityCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthIdentity &&
        this.id == other.id &&
        this.provider == other.provider &&
        this.displayName == other.displayName &&
        this.email == other.email &&
        this.subject == other.subject;
  }

  @override
  int get hashCode =>
      Object.hashAll([id, provider, displayName, email, subject]);

  @override
  String toString() =>
      'AuthIdentity(id: ${id}, provider: ${provider}, displayName: ${displayName}, email: ${email}, subject: ${subject})';

  static ZorphyBoundaryResult<AuthIdentity> fromWire(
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
      return BoundaryErr<AuthIdentity>(
        targetType: 'AuthIdentity',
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
          'provider',
          'displayName',
          'email',
          'subject',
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
    final Object? raw_provider = rawMap['provider'];
    final AuthProviderKind? _provider =
        ZorphyPatchWire.enumByName<AuthProviderKind>(
          AuthProviderKind.values,
          raw_provider,
          providerPointer,
          violations,
        );
    final Object? raw_displayName = rawMap['displayName'];
    final String? _displayName = _boundaryAs<String>(
      raw_displayName,
      displayNamePointer,
      violations,
    );
    final Object? raw_email = rawMap['email'];
    String? _email;
    if (raw_email != null) {
      _email = _boundaryAs<String>(raw_email, emailPointer, violations);
    }
    final Object? raw_subject = rawMap['subject'];
    final String? _subject = _boundaryAs<String>(
      raw_subject,
      subjectPointer,
      violations,
    );
    if (violations.isNotEmpty) {
      return BoundaryErr<AuthIdentity>(
        targetType: 'AuthIdentity',
        violations: violations,
      );
    }
    return BoundaryOk<AuthIdentity>(
      AuthIdentity.fromTrusted(
        id: _id!,
        provider: _provider!,
        displayName: _displayName!,
        email: _email,
        subject: _subject!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding AuthIdentity',
      );
    }
    final map = <String, Object?>{};
    map['id'] = this.id;
    map['provider'] = this.provider.name;
    map['displayName'] = this.displayName;
    final _email = this.email;
    if (_email != null) {
      map['email'] = _email;
    }
    map['subject'] = this.subject;
    return map;
  }

  static ZorphyBoundaryResult<AuthIdentity> fromJson(
    Map<String, dynamic> json,
  ) {
    return AuthIdentity.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [AuthIdentity].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<AuthIdentity, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      idPointer => ZorphyLens<AuthIdentity, Object?>(
        path: idPointer,
        get: (root) => root.id,
        set: (root, value) => root.copyWith(id: value as String),
      ),
      providerPointer => ZorphyLens<AuthIdentity, Object?>(
        path: providerPointer,
        get: (root) => root.provider,
        set: (root, value) =>
            root.copyWith(provider: value as AuthProviderKind),
      ),
      displayNamePointer => ZorphyLens<AuthIdentity, Object?>(
        path: displayNamePointer,
        get: (root) => root.displayName,
        set: (root, value) => root.copyWith(displayName: value as String),
      ),
      emailPointer => ZorphyLens<AuthIdentity, Object?>(
        path: emailPointer,
        get: (root) => root.email,
        set: (root, value) => root.copyWith(email: value as String?),
      ),
      subjectPointer => ZorphyLens<AuthIdentity, Object?>(
        path: subjectPointer,
        get: (root) => root.subject,
        set: (root, value) => root.copyWith(subject: value as String),
      ),
      _ => null,
    };
  }
}

abstract interface class AuthIdentityCopyWith {
  AuthIdentity call({
    String? id,
    AuthProviderKind? provider,
    String? displayName,
    Object? email = _sentinel,
    String? subject,
  });
}

final class _AuthIdentityCopyWith implements AuthIdentityCopyWith {
  const _AuthIdentityCopyWith(this._value);

  final AuthIdentity _value;

  @override
  AuthIdentity call({
    Object? id,
    Object? provider,
    Object? displayName,
    Object? email = _sentinel,
    Object? subject,
  }) {
    _value;
    return AuthIdentity.fromTrusted(
      id: id == null ? _value.id : id as String,
      provider: provider == null
          ? _value.provider
          : provider as AuthProviderKind,
      displayName: displayName == null
          ? _value.displayName
          : displayName as String,
      email: _zorphyCopyWithIdentical(email, _sentinel)
          ? _value.email
          : email as String?,
      subject: subject == null ? _value.subject : subject as String,
    );
  }
}

class AuthIdentityMockData {
  AuthIdentityMockData._();

  static AuthIdentity single({int seed = 0, int depth = 0}) {
    return AuthIdentity.fromTrusted(
      id: 'id-${seed}',
      provider: AuthProviderKind.values[seed % AuthProviderKind.values.length],
      displayName: 'displayname-${seed}',
      email: 'email-${seed}',
      subject: 'subject-${seed}',
    );
  }

  static AuthIdentity? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<AuthIdentity> list({int count = 10}) {
    return List<AuthIdentity>.generate(count, (index) => single(seed: index));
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

/// Typed lenses over [AuthIdentity] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `AuthIdentity.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class AuthIdentityLenses {
  const AuthIdentityLenses();

  ZorphyLens<AuthIdentity, String> get id =>
      const ZorphyLens<AuthIdentity, String>(
        path: AuthIdentity.idPointer,
        get: _getId,
        set: _setId,
      );

  static String _getId(AuthIdentity root) => root.id;

  static AuthIdentity _setId(AuthIdentity root, String value) =>
      root.copyWith(id: value);

  ZorphyLens<AuthIdentity, AuthProviderKind> get provider =>
      const ZorphyLens<AuthIdentity, AuthProviderKind>(
        path: AuthIdentity.providerPointer,
        get: _getProvider,
        set: _setProvider,
      );

  static AuthProviderKind _getProvider(AuthIdentity root) => root.provider;

  static AuthIdentity _setProvider(AuthIdentity root, AuthProviderKind value) =>
      root.copyWith(provider: value);

  ZorphyLens<AuthIdentity, String> get displayName =>
      const ZorphyLens<AuthIdentity, String>(
        path: AuthIdentity.displayNamePointer,
        get: _getDisplayName,
        set: _setDisplayName,
      );

  static String _getDisplayName(AuthIdentity root) => root.displayName;

  static AuthIdentity _setDisplayName(AuthIdentity root, String value) =>
      root.copyWith(displayName: value);

  ZorphyLens<AuthIdentity, String?> get email =>
      const ZorphyLens<AuthIdentity, String?>(
        path: AuthIdentity.emailPointer,
        get: _getEmail,
        set: _setEmail,
      );

  static String? _getEmail(AuthIdentity root) => root.email;

  static AuthIdentity _setEmail(AuthIdentity root, String? value) =>
      root.copyWith(email: value);

  ZorphyLens<AuthIdentity, String> get subject =>
      const ZorphyLens<AuthIdentity, String>(
        path: AuthIdentity.subjectPointer,
        get: _getSubject,
        set: _setSubject,
      );

  static String _getSubject(AuthIdentity root) => root.subject;

  static AuthIdentity _setSubject(AuthIdentity root, String value) =>
      root.copyWith(subject: value);
}

/// Typed field descriptors over [AuthIdentity] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `AuthIdentityFields.all`.
abstract final class AuthIdentityFields {
  static const ZorphyField<AuthIdentity, String> id =
      ZorphyField<AuthIdentity, String>(
        name: 'id',
        jsonKey: 'id',
        pointer: AuthIdentity.idPointer,
        get: _getId,
        set: _setId,
      );

  static const ZorphyField<AuthIdentity, AuthProviderKind> provider =
      ZorphyField<AuthIdentity, AuthProviderKind>(
        name: 'provider',
        jsonKey: 'provider',
        pointer: AuthIdentity.providerPointer,
        get: _getProvider,
        set: _setProvider,
      );

  static const ZorphyField<AuthIdentity, String> displayName =
      ZorphyField<AuthIdentity, String>(
        name: 'displayName',
        jsonKey: 'displayName',
        pointer: AuthIdentity.displayNamePointer,
        get: _getDisplayName,
        set: _setDisplayName,
      );

  static const ZorphyField<AuthIdentity, String?> email =
      ZorphyField<AuthIdentity, String?>(
        name: 'email',
        jsonKey: 'email',
        pointer: AuthIdentity.emailPointer,
        get: _getEmail,
        set: _setEmail,
      );

  static const ZorphyField<AuthIdentity, String> subject =
      ZorphyField<AuthIdentity, String>(
        name: 'subject',
        jsonKey: 'subject',
        pointer: AuthIdentity.subjectPointer,
        get: _getSubject,
        set: _setSubject,
      );

  static final List<ZorphyField<AuthIdentity, Object?>> all =
      List.unmodifiable([
        id.asObject,
        provider.asObject,
        displayName.asObject,
        email.asObject,
        subject.asObject,
      ]);

  static String _getId(AuthIdentity root) => root.id;

  static AuthIdentity _setId(AuthIdentity root, String value) =>
      root.copyWith(id: value);

  static AuthProviderKind _getProvider(AuthIdentity root) => root.provider;

  static AuthIdentity _setProvider(AuthIdentity root, AuthProviderKind value) =>
      root.copyWith(provider: value);

  static String _getDisplayName(AuthIdentity root) => root.displayName;

  static AuthIdentity _setDisplayName(AuthIdentity root, String value) =>
      root.copyWith(displayName: value);

  static String? _getEmail(AuthIdentity root) => root.email;

  static AuthIdentity _setEmail(AuthIdentity root, String? value) =>
      root.copyWith(email: value);

  static String _getSubject(AuthIdentity root) => root.subject;

  static AuthIdentity _setSubject(AuthIdentity root, String value) =>
      root.copyWith(subject: value);
}

/// The reflection-free value descriptor for [AuthIdentity] (arrrrny/zorphy#1167).
final class _AuthIdentityDescriptor
    implements ZorphyValueDescriptor<AuthIdentity> {
  const _AuthIdentityDescriptor._();

  String get typeName {
    return 'AuthIdentity';
  }

  List<Field<AuthIdentity, Object?>> get fields {
    return [
      Field<AuthIdentity, Object?>(
        'id',
        (entity) => entity.id,
        (entity, value) => entity.copyWith(id: value as String),
      ),
      Field<AuthIdentity, Object?>(
        'provider',
        (entity) => entity.provider,
        (entity, value) => entity.copyWith(provider: value as AuthProviderKind),
      ),
      Field<AuthIdentity, Object?>(
        'displayName',
        (entity) => entity.displayName,
        (entity, value) => entity.copyWith(displayName: value as String),
      ),
      Field<AuthIdentity, Object?>(
        'email',
        (entity) => entity.email,
        (entity, value) => entity.copyWith(email: value as String?),
      ),
      Field<AuthIdentity, Object?>(
        'subject',
        (entity) => entity.subject,
        (entity, value) => entity.copyWith(subject: value as String),
      ),
    ];
  }

  Map<String, Object?> toWire(AuthIdentity entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<AuthIdentity> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return AuthIdentity.fromWire(raw, mode: mode);
  }

  Field<AuthIdentity, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}
