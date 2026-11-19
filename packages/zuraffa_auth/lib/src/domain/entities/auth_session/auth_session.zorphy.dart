// dart format width=80
// ignore_for_file: UNNECESSARY_CAST
// ignore_for_file: type=lint

part of 'auth_session.dart';

// **************************************************************************
// ZorphyGenerator
// **************************************************************************

@JsonSerializable(explicitToJson: true, checked: true)
class AuthSession {
  AuthSession({
    required String this.id,
    required AuthIdentity this.identity,
    required AuthToken this.token,
    required int this.createdAt,
    required int this.updatedAt,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) =>
      _$AuthSessionFromJson(json);

  final String id;

  final AuthIdentity identity;

  final AuthToken token;

  final int createdAt;

  final int updatedAt;

  AuthSession copyWith({
    String? id,
    AuthIdentity? identity,
    AuthToken? token,
    int? createdAt,
    int? updatedAt,
  }) {
    return AuthSession(
      id: id ?? this.id,
      identity: identity ?? this.identity,
      token: token ?? this.token,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Returns a copy of this entity with [field] set to [value].
  ///
  /// Delegates to [copyWith]: the receiver is never mutated and a
  /// null [value] keeps the current field value.
  AuthSession copyWithField<T>(Field<AuthSession, T> field, T value) {
    switch (field.name) {
      case 'id':
        return copyWith(id: value as String);
      case 'identity':
        return copyWith(identity: value as AuthIdentity);
      case 'token':
        return copyWith(token: value as AuthToken);
      case 'createdAt':
        return copyWith(createdAt: value as int);
      case 'updatedAt':
        return copyWith(updatedAt: value as int);
      default:
        throw ArgumentError.value(
          field.name,
          'field',
          'AuthSession has no settable field with this name',
        );
    }
  }

  AuthSession copyWithAuthSession({
    String? id,
    AuthIdentity? identity,
    AuthToken? token,
    int? createdAt,
    int? updatedAt,
  }) {
    return copyWith(
      id: id,
      identity: identity,
      token: token,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  AuthSession patchWithAuthSession([AuthSessionPatch? patchInput]) {
    final _patcher = patchInput ?? AuthSessionPatch();
    final _patchMap = _patcher.patchMap;
    return AuthSession(
      id: _patchMap.containsKey(AuthSession$.id)
          ? ((_patchMap[AuthSession$.id] is Function)
                    ? _patchMap[AuthSession$.id](this.id)
                    : (_patchMap[AuthSession$.id] is Patch)
                    ? _patchMap[AuthSession$.id].applyTo(this.id)
                    : _patchMap[AuthSession$.id])
                as String
          : this.id,
      identity: _patchMap.containsKey(AuthSession$.identity)
          ? ((_patchMap[AuthSession$.identity] is Function)
                    ? _patchMap[AuthSession$.identity](this.identity)
                    : (_patchMap[AuthSession$.identity] is Patch)
                    ? _patchMap[AuthSession$.identity].applyTo(this.identity)
                    : _patchMap[AuthSession$.identity])
                as AuthIdentity
          : this.identity,
      token: _patchMap.containsKey(AuthSession$.token)
          ? ((_patchMap[AuthSession$.token] is Function)
                    ? _patchMap[AuthSession$.token](this.token)
                    : (_patchMap[AuthSession$.token] is Patch)
                    ? _patchMap[AuthSession$.token].applyTo(this.token)
                    : _patchMap[AuthSession$.token])
                as AuthToken
          : this.token,
      createdAt: _patchMap.containsKey(AuthSession$.createdAt)
          ? ((_patchMap[AuthSession$.createdAt] is Function)
                    ? _patchMap[AuthSession$.createdAt](this.createdAt)
                    : (_patchMap[AuthSession$.createdAt] is Patch)
                    ? _patchMap[AuthSession$.createdAt].applyTo(this.createdAt)
                    : _patchMap[AuthSession$.createdAt])
                as int
          : this.createdAt,
      updatedAt: _patchMap.containsKey(AuthSession$.updatedAt)
          ? ((_patchMap[AuthSession$.updatedAt] is Function)
                    ? _patchMap[AuthSession$.updatedAt](this.updatedAt)
                    : (_patchMap[AuthSession$.updatedAt] is Patch)
                    ? _patchMap[AuthSession$.updatedAt].applyTo(this.updatedAt)
                    : _patchMap[AuthSession$.updatedAt])
                as int
          : this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthSession &&
        id == other.id &&
        identity == other.identity &&
        token == other.token &&
        createdAt == other.createdAt &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode {
    return Object.hash(
      this.id,
      this.identity,
      this.token,
      this.createdAt,
      this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'AuthSession(' +
        'id: ${id}' +
        ', ' +
        'identity: ${identity}' +
        ', ' +
        'token: ${token}' +
        ', ' +
        'createdAt: ${createdAt}' +
        ', ' +
        'updatedAt: ${updatedAt})';
  }

  Map<String, dynamic> toJsonLean() {
    final Map<String, dynamic> data = _$AuthSessionToJson(this);
    _sanitizeJson(data);
    return data;
  }

  dynamic _sanitizeJson(dynamic json) {
    if (json is Map<String, dynamic>) {
      json.remove('__typename');
      return json..forEach((key, value) {
        json[key] = _sanitizeJson(value);
      });
    } else if (json is List) {
      return json.map((e) => _sanitizeJson(e)).toList();
    }
    return json;
  }
}

extension AuthSessionPropertyHelpers on AuthSession {
  bool get hasId {
    return this.id.isNotEmpty;
  }

  bool get noId {
    return this.id.isEmpty;
  }
}

extension AuthSessionSerialization on AuthSession {
  Map<String, dynamic> toJson() {
    return _$AuthSessionToJson(this);
  }
}

enum AuthSession$ { id, identity, token, createdAt, updatedAt }

class AuthSessionPatch extends PatchBase<AuthSession, AuthSession$> {
  AuthSession applyTo(AuthSession entity) {
    return entity.patchWithAuthSession(this);
  }

  AuthSessionPatch withId(String? value) {
    patchMap[AuthSession$.id] = value;
    return this;
  }

  AuthSessionPatch withIdentity(AuthIdentity? value) {
    patchMap[AuthSession$.identity] = value;
    return this;
  }

  AuthSessionPatch withIdentityPatch(AuthIdentityPatch patch) {
    patchMap[AuthSession$.identity] = patch;
    return this;
  }

  AuthSessionPatch withIdentityPatchFunc(
    AuthIdentityPatch Function(AuthIdentityPatch) patch,
  ) {
    patchMap[AuthSession$.identity] = (dynamic current) {
      var currentPatch = AuthIdentityPatch();
      return patch(currentPatch).applyTo(current as AuthIdentity);
    };
    return this;
  }

  AuthSessionPatch withToken(AuthToken? value) {
    patchMap[AuthSession$.token] = value;
    return this;
  }

  AuthSessionPatch withTokenPatch(AuthTokenPatch patch) {
    patchMap[AuthSession$.token] = patch;
    return this;
  }

  AuthSessionPatch withTokenPatchFunc(
    AuthTokenPatch Function(AuthTokenPatch) patch,
  ) {
    patchMap[AuthSession$.token] = (dynamic current) {
      var currentPatch = AuthTokenPatch();
      return patch(currentPatch).applyTo(current as AuthToken);
    };
    return this;
  }

  AuthSessionPatch withCreatedAt(int? value) {
    patchMap[AuthSession$.createdAt] = value;
    return this;
  }

  AuthSessionPatch withUpdatedAt(int? value) {
    patchMap[AuthSession$.updatedAt] = value;
    return this;
  }
}

/// Field descriptors for [AuthSession] query construction
abstract final class AuthSessionFields {
  static const id = Field<AuthSession, String>('id', _$id);

  static const identity = Field<AuthSession, AuthIdentity>(
    'identity',
    _$identity,
  );

  static const token = Field<AuthSession, AuthToken>('token', _$token);

  static const createdAt = Field<AuthSession, int>('createdAt', _$createdAt);

  static const updatedAt = Field<AuthSession, int>('updatedAt', _$updatedAt);

  static String _$id(AuthSession e) {
    return e.id;
  }

  static AuthIdentity _$identity(AuthSession e) {
    return e.identity;
  }

  static AuthToken _$token(AuthSession e) {
    return e.token;
  }

  static int _$createdAt(AuthSession e) {
    return e.createdAt;
  }

  static int _$updatedAt(AuthSession e) {
    return e.updatedAt;
  }
}

extension AuthSessionCompareE on AuthSession {
  Map<String, dynamic> compareToAuthSession(AuthSession other) {
    final Map<String, dynamic> diff = {};

    if (id != other.id) {
      diff['id'] = () => other.id;
    }

    if (identity != other.identity) {
      diff['identity'] = () => other.identity;
    }

    if (token != other.token) {
      diff['token'] = () => other.token;
    }

    if (createdAt != other.createdAt) {
      diff['createdAt'] = () => other.createdAt;
    }

    if (updatedAt != other.updatedAt) {
      diff['updatedAt'] = () => other.updatedAt;
    }
    return diff;
  }
}
