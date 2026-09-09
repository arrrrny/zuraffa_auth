// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_token.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AuthToken _$AuthTokenFromJson(Map<String, dynamic> json) =>
    $checkedCreate('AuthToken', json, ($checkedConvert) {
      final val = AuthToken(
        accessToken: $checkedConvert('accessToken', (v) => v as String),
        refreshToken: $checkedConvert('refreshToken', (v) => v as String?),
        tokenType: $checkedConvert('tokenType', (v) => v as String),
        expiresAt: $checkedConvert('expiresAt', (v) => (v as num?)?.toInt()),
        scope: $checkedConvert('scope', (v) => v as String?),
      );
      return val;
    });

Map<String, dynamic> _$AuthTokenToJson(AuthToken instance) => <String, dynamic>{
  'accessToken': instance.accessToken,
  'refreshToken': ?instance.refreshToken,
  'tokenType': instance.tokenType,
  'expiresAt': ?instance.expiresAt,
  'scope': ?instance.scope,
};
