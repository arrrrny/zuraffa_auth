import 'dart:io';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_macos/zuraffa_auth_macos.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

SessionSnapshot _snapshot(String id) => SessionSnapshot.fromTrusted(
  metadata: SessionMeta.fromTrusted(
    id: id,
    type: 'auth',
    origin: 'zuraffa://auth',
    profileId: 'macos',
    createdAt: 1000,
    updatedAt: 1000,
  ),
  cookies: const <CookieRecord>[],
  partitions: const <StoragePartition>[],
  credentials: const <String, String>{},
);

Future<void> main() async {
  final ctx = ZfaContext.root();
  final kv = <String, String>{};
  final argsLog = <Map<String, Object?>>[];
  var failEntitlement = false;

  final channel = MacosAuthChannel(
    invoke: (method, args) {
      argsLog.add(Map<String, Object?>.of(args));
      if (failEntitlement) {
        failEntitlement = false;
        return <String, Object?>{
          'error': <String, Object?>{
            'code': 'entitlement_missing',
            'message': 'keychain-access-groups missing',
          },
        };
      }
      switch (method) {
        case 'authorize':
          return <String, Object?>{
            'accessToken': 'mac-access-1',
            'refreshToken': 'mac-refresh-1',
            'tokenType': 'Bearer',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
            'subject': 'mac-user-1',
            'displayName': 'Ada macOS',
            'email': 'ada@mac.dev',
          };
        case 'refreshCredential':
          return <String, Object?>{
            'accessToken': 'mac-access-2',
            'refreshToken': 'mac-refresh-2',
            'tokenType': 'Bearer',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 7200000,
          };
        case 'revokeCredential':
          return <String, Object?>{'revoked': true};
        case 'secureWrite':
          final partitions = args['partitions'] as List?;
          final owner = (partitions != null && partitions.isNotEmpty)
              ? partitions.first as String
              : 'default';
          kv['$owner|${args['key'] as String}'] = args['value'] as String;
          return <String, Object?>{'written': true};
        case 'secureRead':
          final key = args['key'] as String;
          final entry = kv.entries.where((e) => e.key.endsWith('|$key'));
          return entry.isEmpty
              ? null
              : <String, Object?>{'value': entry.first.value};
        case 'secureKeys':
          final prefix = args['prefix'] as String;
          final keys = kv.keys
              .map((k) => k.split('|').last)
              .where((k) => k.startsWith(prefix))
              .toSet()
              .toList();
          return <String, Object?>{'keys': keys};
        case 'secureDelete':
          final key = args['key'] as String;
          final toRemove = kv.keys.where((k) => k.endsWith('|$key')).toList();
          for (final k in toRemove) {
            kv.remove(k);
          }
          return <String, Object?>{'deleted': toRemove.isNotEmpty};
        default:
          throw StateError('Unexpected method: $method');
      }
    },
  );

  // MacosAuthContext + MacosCredentialAuthProvider.
  const ctxA = MacosAuthContext(bundleId: 'dev.zuraffa.appA', teamId: 'TEAMA');
  const ctxB = MacosAuthContext(bundleId: 'dev.zuraffa.appB', teamId: 'TEAMB');
  final provider = MacosCredentialAuthProvider(channel: channel, context: ctxA);
  _expect(
    provider.id == MacosCredentialAuthProvider.defaultId,
    'Default macOS provider id mismatch',
  );

  final signInRes = await provider.signIn(
    const AuthCredentials(identifier: 'ada@mac.dev', secret: 'touchid'),
    ctx,
  );
  _expect(signInRes.isOk, 'macOS signIn should succeed');
  _expect(
    argsLog.last['bundleId'] == 'dev.zuraffa.appA' &&
        argsLog.last['dataProtection'] == true,
    'macOS signIn must include bundleId and dataProtection',
  );

  // MacosAuthException taxonomy via channel error.
  failEntitlement = true;
  final entErr = await provider.signIn(
    const AuthCredentials(identifier: 'ada@mac.dev', secret: 'touchid'),
    ctx,
  );
  _expect(
    entErr.errorOrNull is PolicyDeniedFailure &&
        entErr.errorOrNull?.code == 'entitlement_missing',
    'entitlement_missing must map to PolicyDeniedFailure',
  );

  final refreshed = await provider.refresh(signInRes.valueOrNull!.token, ctx);
  _expect(
    refreshed.valueOrNull?.accessToken == 'mac-access-2',
    'macOS refresh must rotate accessToken',
  );
  _expect(
    (await provider.signOut(refreshed.valueOrNull!, ctx)).isOk,
    'macOS signOut must succeed',
  );

  // Partition-scoped writes in MacosKeychainSessionStore.
  final storeA = MacosKeychainSessionStore(channel: channel, context: ctxA);
  final storeB = MacosKeychainSessionStore(
    channel: channel,
    context: ctxB,
    dataProtection: false,
  );
  _expect((await storeA.save(_snapshot('sA'), ctx)).isOk, 'storeA save failed');
  _expect(
    (argsLog.last['partitions'] as List).single == 'dev.zuraffa.appA' &&
        argsLog.last['dataProtection'] == true,
    'storeA write must carry appA partition and dataProtection: true',
  );
  _expect((await storeB.save(_snapshot('sB'), ctx)).isOk, 'storeB save failed');
  _expect(
    (argsLog.last['partitions'] as List).single == 'dev.zuraffa.appB' &&
        argsLog.last['dataProtection'] == false,
    'storeB write must carry appB partition and dataProtection: false',
  );
  _expect(
    kv.containsKey('dev.zuraffa.appA|zuraffa-auth.session.sA') &&
        kv.containsKey('dev.zuraffa.appB|zuraffa-auth.session.sB'),
    'partition owners must remain isolated in fake Keychain store',
  );
  _expect(
    (await storeA.load('sA', ctx)).valueOrNull?.metadata.id == 'sA',
    'storeA load failed',
  );
  _expect(
    (await storeA.delete('sA', ctx)).valueOrNull == true,
    'storeA delete failed',
  );

  // MacosSecureCredentialProvider.
  final creds = MacosSecureCredentialProvider(channel: channel, context: ctxA);
  _expect((await creds.write('k1', 'v1')).isOk, 'macOS cred write failed');
  _expect(
    (argsLog.last['partitions'] as List).single == 'dev.zuraffa.appA',
    'macOS cred write must include partition owner',
  );
  _expect((await creds.read('k1')).valueOrNull == 'v1', 'cred read mismatch');
  _expect((await creds.delete('k1')).isOk, 'macOS cred delete failed');

  // Direct exception conversion check.
  const ex = MacosAuthException(
    'interaction_not_allowed',
    'locked',
    recoverable: true,
  );
  _expect(
    ex.toFailure() is PolicyDeniedFailure,
    'interaction_not_allowed must map to PolicyDeniedFailure',
  );

  MacosAuthChannel.registerWith(invoke: channel.invoke);
  _expect(
    authPlatform.port is MacosAuthChannel,
    'MacosAuthChannel.registerWith must install MacosAuthChannel',
  );
  await authPlatform.resetForTesting();

  stdout.writeln(
    '[PASS] REQ-09: MacosAuthChannel, MacosAuthContext, MacosAuthException, '
    'MacosCredentialAuthProvider, MacosKeychainSessionStore, '
    'MacosSecureCredentialProvider',
  );
  stdout.writeln('ALL CHECKS PASSED');
}
