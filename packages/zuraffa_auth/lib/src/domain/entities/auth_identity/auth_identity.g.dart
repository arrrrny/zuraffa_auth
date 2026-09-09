// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_identity.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AuthIdentity _$AuthIdentityFromJson(Map<String, dynamic> json) =>
    $checkedCreate('AuthIdentity', json, ($checkedConvert) {
      final val = AuthIdentity(
        id: $checkedConvert('id', (v) => v as String),
        provider: $checkedConvert(
          'provider',
          (v) => $enumDecode(_$AuthProviderKindEnumMap, v),
        ),
        displayName: $checkedConvert('displayName', (v) => v as String),
        email: $checkedConvert('email', (v) => v as String?),
        subject: $checkedConvert('subject', (v) => v as String),
      );
      return val;
    });

Map<String, dynamic> _$AuthIdentityToJson(AuthIdentity instance) =>
    <String, dynamic>{
      'id': instance.id,
      'provider': _$AuthProviderKindEnumMap[instance.provider]!,
      'displayName': instance.displayName,
      'email': ?instance.email,
      'subject': instance.subject,
    };

const _$AuthProviderKindEnumMap = {
  AuthProviderKind.password: 'password',
  AuthProviderKind.oauth: 'oauth',
  AuthProviderKind.apiKey: 'apiKey',
  AuthProviderKind.anonymous: 'anonymous',
  AuthProviderKind.biometric: 'biometric',
};
