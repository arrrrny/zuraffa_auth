// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_session.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AuthSession _$AuthSessionFromJson(Map<String, dynamic> json) =>
    $checkedCreate('AuthSession', json, ($checkedConvert) {
      final val = AuthSession(
        id: $checkedConvert('id', (v) => v as String),
        identity: $checkedConvert(
          'identity',
          (v) => AuthIdentity.fromJson(v as Map<String, dynamic>),
        ),
        token: $checkedConvert(
          'token',
          (v) => AuthToken.fromJson(v as Map<String, dynamic>),
        ),
        createdAt: $checkedConvert('createdAt', (v) => (v as num).toInt()),
        updatedAt: $checkedConvert('updatedAt', (v) => (v as num).toInt()),
      );
      return val;
    });

Map<String, dynamic> _$AuthSessionToJson(AuthSession instance) =>
    <String, dynamic>{
      'id': instance.id,
      'identity': instance.identity.toJson(),
      'token': instance.token.toJson(),
      'createdAt': instance.createdAt,
      'updatedAt': instance.updatedAt,
    };
