// dart format width=80
// ignore_for_file: UNNECESSARY_CAST
// ignore_for_file: type=lint

part of 'auth_token.dart';

// **************************************************************************
// ZorphyGenerator
// **************************************************************************

@JsonSerializable(explicitToJson: true, checked: true)
class AuthToken {
  AuthToken({
    required String this.accessToken,
    String? this.refreshToken,
    required String this.tokenType,
    int? this.expiresAt,
    String? this.scope,
  });

  factory AuthToken.fromJson(Map<String, dynamic> json) =>
      _$AuthTokenFromJson(json);

  final String accessToken;

  final String? refreshToken;

  final String tokenType;

  final int? expiresAt;

  final String? scope;

  AuthToken copyWith({
    String? accessToken,
    String? refreshToken,
    String? tokenType,
    int? expiresAt,
    String? scope,
  }) {
    return AuthToken(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenType: tokenType ?? this.tokenType,
      expiresAt: expiresAt ?? this.expiresAt,
      scope: scope ?? this.scope,
    );
  }

  /// Returns a copy of this entity with [field] set to [value].
  ///
  /// Delegates to [copyWith]: the receiver is never mutated and a
  /// null [value] keeps the current field value.
  AuthToken copyWithField<T>(Field<AuthToken, T> field, T value) {
    switch (field.name) {
      case 'accessToken':
        return copyWith(accessToken: value as String);
      case 'refreshToken':
        return copyWith(refreshToken: value as String?);
      case 'tokenType':
        return copyWith(tokenType: value as String);
      case 'expiresAt':
        return copyWith(expiresAt: value as int?);
      case 'scope':
        return copyWith(scope: value as String?);
      default:
        throw ArgumentError.value(
          field.name,
          'field',
          'AuthToken has no settable field with this name',
        );
    }
  }

  AuthToken copyWithAuthToken({
    String? accessToken,
    String? refreshToken,
    String? tokenType,
    int? expiresAt,
    String? scope,
  }) {
    return copyWith(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
      expiresAt: expiresAt,
      scope: scope,
    );
  }

  AuthToken patchWithAuthToken([AuthTokenPatch? patchInput]) {
    final _patcher = patchInput ?? AuthTokenPatch();
    final _patchMap = _patcher.patchMap;
    return AuthToken(
      accessToken: _patchMap.containsKey(AuthToken$.accessToken)
          ? ((_patchMap[AuthToken$.accessToken] is Function)
                    ? _patchMap[AuthToken$.accessToken](this.accessToken)
                    : (_patchMap[AuthToken$.accessToken] is Patch)
                    ? _patchMap[AuthToken$.accessToken].applyTo(
                        this.accessToken,
                      )
                    : _patchMap[AuthToken$.accessToken])
                as String
          : this.accessToken,
      refreshToken: _patchMap.containsKey(AuthToken$.refreshToken)
          ? ((_patchMap[AuthToken$.refreshToken] is Function)
                    ? _patchMap[AuthToken$.refreshToken](this.refreshToken)
                    : (_patchMap[AuthToken$.refreshToken] is Patch)
                    ? _patchMap[AuthToken$.refreshToken].applyTo(
                        this.refreshToken,
                      )
                    : _patchMap[AuthToken$.refreshToken])
                as String?
          : this.refreshToken,
      tokenType: _patchMap.containsKey(AuthToken$.tokenType)
          ? ((_patchMap[AuthToken$.tokenType] is Function)
                    ? _patchMap[AuthToken$.tokenType](this.tokenType)
                    : (_patchMap[AuthToken$.tokenType] is Patch)
                    ? _patchMap[AuthToken$.tokenType].applyTo(this.tokenType)
                    : _patchMap[AuthToken$.tokenType])
                as String
          : this.tokenType,
      expiresAt: _patchMap.containsKey(AuthToken$.expiresAt)
          ? ((_patchMap[AuthToken$.expiresAt] is Function)
                    ? _patchMap[AuthToken$.expiresAt](this.expiresAt)
                    : (_patchMap[AuthToken$.expiresAt] is Patch)
                    ? _patchMap[AuthToken$.expiresAt].applyTo(this.expiresAt)
                    : _patchMap[AuthToken$.expiresAt])
                as int?
          : this.expiresAt,
      scope: _patchMap.containsKey(AuthToken$.scope)
          ? ((_patchMap[AuthToken$.scope] is Function)
                    ? _patchMap[AuthToken$.scope](this.scope)
                    : (_patchMap[AuthToken$.scope] is Patch)
                    ? _patchMap[AuthToken$.scope].applyTo(this.scope)
                    : _patchMap[AuthToken$.scope])
                as String?
          : this.scope,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthToken &&
        accessToken == other.accessToken &&
        refreshToken == other.refreshToken &&
        tokenType == other.tokenType &&
        expiresAt == other.expiresAt &&
        scope == other.scope;
  }

  @override
  int get hashCode {
    return Object.hash(
      this.accessToken,
      this.refreshToken,
      this.tokenType,
      this.expiresAt,
      this.scope,
    );
  }

  @override
  String toString() {
    return 'AuthToken(' +
        'accessToken: ${accessToken}' +
        ', ' +
        'refreshToken: ${refreshToken}' +
        ', ' +
        'tokenType: ${tokenType}' +
        ', ' +
        'expiresAt: ${expiresAt}' +
        ', ' +
        'scope: ${scope})';
  }

  Map<String, dynamic> toJsonLean() {
    final Map<String, dynamic> data = _$AuthTokenToJson(this);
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

extension AuthTokenPropertyHelpers on AuthToken {
  bool get hasAccessToken {
    return this.accessToken.isNotEmpty;
  }

  bool get noAccessToken {
    return this.accessToken.isEmpty;
  }

  bool get hasRefreshToken {
    return this.refreshToken?.isNotEmpty == true;
  }

  bool get noRefreshToken {
    return this.refreshToken?.isEmpty ?? true;
  }

  String get refreshTokenRequired {
    return this.refreshToken ??
        (throw StateError('refreshToken is required but was null'));
  }

  bool get hasTokenType {
    return this.tokenType.isNotEmpty;
  }

  bool get noTokenType {
    return this.tokenType.isEmpty;
  }

  bool get hasExpiresAt {
    return this.expiresAt != null;
  }

  bool get noExpiresAt {
    return this.expiresAt == null;
  }

  int get expiresAtRequired {
    return this.expiresAt ??
        (throw StateError('expiresAt is required but was null'));
  }

  bool get hasScope {
    return this.scope?.isNotEmpty == true;
  }

  bool get noScope {
    return this.scope?.isEmpty ?? true;
  }

  String get scopeRequired {
    return this.scope ?? (throw StateError('scope is required but was null'));
  }
}

extension AuthTokenSerialization on AuthToken {
  Map<String, dynamic> toJson() {
    return _$AuthTokenToJson(this);
  }
}

enum AuthToken$ { accessToken, refreshToken, tokenType, expiresAt, scope }

class AuthTokenPatch extends PatchBase<AuthToken, AuthToken$> {
  AuthToken applyTo(AuthToken entity) {
    return entity.patchWithAuthToken(this);
  }

  AuthTokenPatch withAccessToken(String? value) {
    patchMap[AuthToken$.accessToken] = value;
    return this;
  }

  AuthTokenPatch withRefreshToken(String? value) {
    patchMap[AuthToken$.refreshToken] = value;
    return this;
  }

  AuthTokenPatch withTokenType(String? value) {
    patchMap[AuthToken$.tokenType] = value;
    return this;
  }

  AuthTokenPatch withExpiresAt(int? value) {
    patchMap[AuthToken$.expiresAt] = value;
    return this;
  }

  AuthTokenPatch withScope(String? value) {
    patchMap[AuthToken$.scope] = value;
    return this;
  }
}

/// Field descriptors for [AuthToken] query construction
abstract final class AuthTokenFields {
  static const accessToken = Field<AuthToken, String>(
    'accessToken',
    _$accessToken,
  );

  static const refreshToken = Field<AuthToken, String?>(
    'refreshToken',
    _$refreshToken,
  );

  static const tokenType = Field<AuthToken, String>('tokenType', _$tokenType);

  static const expiresAt = Field<AuthToken, int?>('expiresAt', _$expiresAt);

  static const scope = Field<AuthToken, String?>('scope', _$scope);

  static String _$accessToken(AuthToken e) {
    return e.accessToken;
  }

  static String? _$refreshToken(AuthToken e) {
    return e.refreshToken;
  }

  static String _$tokenType(AuthToken e) {
    return e.tokenType;
  }

  static int? _$expiresAt(AuthToken e) {
    return e.expiresAt;
  }

  static String? _$scope(AuthToken e) {
    return e.scope;
  }
}

extension AuthTokenCompareE on AuthToken {
  Map<String, dynamic> compareToAuthToken(AuthToken other) {
    final Map<String, dynamic> diff = {};

    if (accessToken != other.accessToken) {
      diff['accessToken'] = () => other.accessToken;
    }

    if (refreshToken != other.refreshToken) {
      diff['refreshToken'] = () => other.refreshToken;
    }

    if (tokenType != other.tokenType) {
      diff['tokenType'] = () => other.tokenType;
    }

    if (expiresAt != other.expiresAt) {
      diff['expiresAt'] = () => other.expiresAt;
    }

    if (scope != other.scope) {
      diff['scope'] = () => other.scope;
    }
    return diff;
  }
}
