// dart format width=80
// ignore_for_file: UNNECESSARY_CAST
// ignore_for_file: type=lint

part of 'auth_identity.dart';

// **************************************************************************
// ZorphyGenerator
// **************************************************************************

@JsonSerializable(explicitToJson: true, checked: true)
class AuthIdentity {
  AuthIdentity({
    required String this.id,
    required AuthProviderKind this.provider,
    required String this.displayName,
    String? this.email,
    required String this.subject,
  });

  factory AuthIdentity.fromJson(Map<String, dynamic> json) =>
      _$AuthIdentityFromJson(json);

  final String id;

  final AuthProviderKind provider;

  final String displayName;

  final String? email;

  final String subject;

  AuthIdentity copyWith({
    String? id,
    AuthProviderKind? provider,
    String? displayName,
    String? email,
    String? subject,
  }) {
    return AuthIdentity(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      subject: subject ?? this.subject,
    );
  }

  /// Returns a copy of this entity with [field] set to [value].
  ///
  /// Delegates to [copyWith]: the receiver is never mutated and a
  /// null [value] keeps the current field value.
  AuthIdentity copyWithField<T>(Field<AuthIdentity, T> field, T value) {
    switch (field.name) {
      case 'id':
        return copyWith(id: value as String);
      case 'provider':
        return copyWith(provider: value as AuthProviderKind);
      case 'displayName':
        return copyWith(displayName: value as String);
      case 'email':
        return copyWith(email: value as String?);
      case 'subject':
        return copyWith(subject: value as String);
      default:
        throw ArgumentError.value(
          field.name,
          'field',
          'AuthIdentity has no settable field with this name',
        );
    }
  }

  AuthIdentity copyWithAuthIdentity({
    String? id,
    AuthProviderKind? provider,
    String? displayName,
    String? email,
    String? subject,
  }) {
    return copyWith(
      id: id,
      provider: provider,
      displayName: displayName,
      email: email,
      subject: subject,
    );
  }

  AuthIdentity patchWithAuthIdentity([AuthIdentityPatch? patchInput]) {
    final _patcher = patchInput ?? AuthIdentityPatch();
    final _patchMap = _patcher.patchMap;
    return AuthIdentity(
      id: _patchMap.containsKey(AuthIdentity$.id)
          ? ((_patchMap[AuthIdentity$.id] is Function)
                    ? _patchMap[AuthIdentity$.id](this.id)
                    : (_patchMap[AuthIdentity$.id] is Patch)
                    ? _patchMap[AuthIdentity$.id].applyTo(this.id)
                    : _patchMap[AuthIdentity$.id])
                as String
          : this.id,
      provider: _patchMap.containsKey(AuthIdentity$.provider)
          ? ((_patchMap[AuthIdentity$.provider] is Function)
                    ? _patchMap[AuthIdentity$.provider](this.provider)
                    : (_patchMap[AuthIdentity$.provider] is Patch)
                    ? _patchMap[AuthIdentity$.provider].applyTo(this.provider)
                    : _patchMap[AuthIdentity$.provider])
                as AuthProviderKind
          : this.provider,
      displayName: _patchMap.containsKey(AuthIdentity$.displayName)
          ? ((_patchMap[AuthIdentity$.displayName] is Function)
                    ? _patchMap[AuthIdentity$.displayName](this.displayName)
                    : (_patchMap[AuthIdentity$.displayName] is Patch)
                    ? _patchMap[AuthIdentity$.displayName].applyTo(
                        this.displayName,
                      )
                    : _patchMap[AuthIdentity$.displayName])
                as String
          : this.displayName,
      email: _patchMap.containsKey(AuthIdentity$.email)
          ? ((_patchMap[AuthIdentity$.email] is Function)
                    ? _patchMap[AuthIdentity$.email](this.email)
                    : (_patchMap[AuthIdentity$.email] is Patch)
                    ? _patchMap[AuthIdentity$.email].applyTo(this.email)
                    : _patchMap[AuthIdentity$.email])
                as String?
          : this.email,
      subject: _patchMap.containsKey(AuthIdentity$.subject)
          ? ((_patchMap[AuthIdentity$.subject] is Function)
                    ? _patchMap[AuthIdentity$.subject](this.subject)
                    : (_patchMap[AuthIdentity$.subject] is Patch)
                    ? _patchMap[AuthIdentity$.subject].applyTo(this.subject)
                    : _patchMap[AuthIdentity$.subject])
                as String
          : this.subject,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthIdentity &&
        id == other.id &&
        provider == other.provider &&
        displayName == other.displayName &&
        email == other.email &&
        subject == other.subject;
  }

  @override
  int get hashCode {
    return Object.hash(
      this.id,
      this.provider,
      this.displayName,
      this.email,
      this.subject,
    );
  }

  @override
  String toString() {
    return 'AuthIdentity(' +
        'id: ${id}' +
        ', ' +
        'provider: ${provider}' +
        ', ' +
        'displayName: ${displayName}' +
        ', ' +
        'email: ${email}' +
        ', ' +
        'subject: ${subject})';
  }

  Map<String, dynamic> toJsonLean() {
    final Map<String, dynamic> data = _$AuthIdentityToJson(this);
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

extension AuthIdentityPropertyHelpers on AuthIdentity {
  bool get hasId {
    return this.id.isNotEmpty;
  }

  bool get noId {
    return this.id.isEmpty;
  }

  bool get isProviderPassword {
    return this.provider == AuthProviderKind.password;
  }

  bool get isProviderOauth {
    return this.provider == AuthProviderKind.oauth;
  }

  bool get isProviderApiKey {
    return this.provider == AuthProviderKind.apiKey;
  }

  bool get isProviderAnonymous {
    return this.provider == AuthProviderKind.anonymous;
  }

  bool get isProviderBiometric {
    return this.provider == AuthProviderKind.biometric;
  }

  bool get hasDisplayName {
    return this.displayName.isNotEmpty;
  }

  bool get noDisplayName {
    return this.displayName.isEmpty;
  }

  bool get hasEmail {
    return this.email?.isNotEmpty == true;
  }

  bool get noEmail {
    return this.email?.isEmpty ?? true;
  }

  String get emailRequired {
    return this.email ?? (throw StateError('email is required but was null'));
  }

  bool get hasSubject {
    return this.subject.isNotEmpty;
  }

  bool get noSubject {
    return this.subject.isEmpty;
  }
}

extension AuthIdentitySerialization on AuthIdentity {
  Map<String, dynamic> toJson() {
    return _$AuthIdentityToJson(this);
  }
}

enum AuthIdentity$ { id, provider, displayName, email, subject }

class AuthIdentityPatch extends PatchBase<AuthIdentity, AuthIdentity$> {
  AuthIdentity applyTo(AuthIdentity entity) {
    return entity.patchWithAuthIdentity(this);
  }

  AuthIdentityPatch withId(String? value) {
    patchMap[AuthIdentity$.id] = value;
    return this;
  }

  AuthIdentityPatch withProvider(AuthProviderKind? value) {
    patchMap[AuthIdentity$.provider] = value;
    return this;
  }

  AuthIdentityPatch withDisplayName(String? value) {
    patchMap[AuthIdentity$.displayName] = value;
    return this;
  }

  AuthIdentityPatch withEmail(String? value) {
    patchMap[AuthIdentity$.email] = value;
    return this;
  }

  AuthIdentityPatch withSubject(String? value) {
    patchMap[AuthIdentity$.subject] = value;
    return this;
  }
}

/// Field descriptors for [AuthIdentity] query construction
abstract final class AuthIdentityFields {
  static const id = Field<AuthIdentity, String>('id', _$id);

  static const provider = Field<AuthIdentity, AuthProviderKind>(
    'provider',
    _$provider,
  );

  static const displayName = Field<AuthIdentity, String>(
    'displayName',
    _$displayName,
  );

  static const email = Field<AuthIdentity, String?>('email', _$email);

  static const subject = Field<AuthIdentity, String>('subject', _$subject);

  static String _$id(AuthIdentity e) {
    return e.id;
  }

  static AuthProviderKind _$provider(AuthIdentity e) {
    return e.provider;
  }

  static String _$displayName(AuthIdentity e) {
    return e.displayName;
  }

  static String? _$email(AuthIdentity e) {
    return e.email;
  }

  static String _$subject(AuthIdentity e) {
    return e.subject;
  }
}

extension AuthIdentityCompareE on AuthIdentity {
  Map<String, dynamic> compareToAuthIdentity(AuthIdentity other) {
    final Map<String, dynamic> diff = {};

    if (id != other.id) {
      diff['id'] = () => other.id;
    }

    if (provider != other.provider) {
      diff['provider'] = () => other.provider;
    }

    if (displayName != other.displayName) {
      diff['displayName'] = () => other.displayName;
    }

    if (email != other.email) {
      diff['email'] = () => other.email;
    }

    if (subject != other.subject) {
      diff['subject'] = () => other.subject;
    }
    return diff;
  }
}
