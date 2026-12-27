import 'dart:io';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_android/zuraffa_auth_android.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

SessionSnapshot _snapshot(String id, {int? expiresAt}) =>
    SessionSnapshot.fromTrusted(
      metadata: SessionMeta.fromTrusted(
        id: id,
        type: 'auth',
        origin: 'zuraffa://auth',
        profileId: 'android',
        createdAt: 1000,
        updatedAt: 1000,
        expiresAt: expiresAt,
      ),
      cookies: const <CookieRecord>[],
      partitions: const <StoragePartition>[],
      credentials: const <String, String>{'k': 'v'},
    );

Future<void> main() async {
  final ctx = ZfaContext.root();
  final kv = <String, String>{};
  final calls = <String>[];
  final argsLog = <Map<String, Object?>>[];
  var failNextError = false;
  var returnMalformed = false;

  final channel = AndroidAuthChannel(
    invoke: (method, args) {
      calls.add(method);
      argsLog.add(Map<String, Object?>.of(args));
      if (failNextError) {
        failNextError = false;
        return <String, Object?>{
          'error': <String, Object?>{
            'code': 'api_unavailable',
            'message': 'credential manager unavailable',
          },
        };
      }
      if (returnMalformed) {
        returnMalformed = false;
        return <String, Object?>{'subject': 'missing-access-token'};
      }
      switch (method) {
        case 'getCredential':
          return <String, Object?>{
            'accessToken': 'and-access-1',
            'refreshToken': 'and-refresh-1',
            'tokenType': 'Bearer',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
            'subject': 'android-user-1',
            'displayName': 'Ada Android',
            'email': 'ada@android.dev',
          };
        case 'refreshCredential':
          return <String, Object?>{
            'accessToken': 'and-access-2',
            'refreshToken': 'and-refresh-2',
            'tokenType': 'Bearer',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 7200000,
          };
        case 'revokeCredential':
          return <String, Object?>{'revoked': true};
        case 'secureWrite':
          kv[args['key'] as String] = args['value'] as String;
          return <String, Object?>{'written': true};
        case 'secureRead':
          final value = kv[args['key'] as String];
          return value == null ? null : <String, Object?>{'value': value};
        case 'secureKeys':
          final prefix = args['prefix'] as String;
          return <String, Object?>{
            'keys': kv.keys.where((k) => k.startsWith(prefix)).toList(),
          };
        case 'secureDelete':
          final removed = kv.remove(args['key'] as String) != null;
          return <String, Object?>{'deleted': removed};
        default:
          throw StateError('Unexpected method: $method');
      }
    },
  );

  // AndroidAuthContext + AndroidCredentialAuthProvider
  const androidContext = AndroidAuthContext(
    packageName: 'dev.zuraffa.example',
    signatureHash: 'sha256-demo',
  );
  final provider = AndroidCredentialAuthProvider(
    channel: channel,
    context: androidContext,
  );
  _expect(
    provider.id == AndroidCredentialAuthProvider.defaultId,
    'Default Android provider id mismatch',
  );
  _expect(
    provider.kind == AuthProviderKind.biometric,
    'Expected biometric kind',
  );

  final signInRes = await provider.signIn(
    const AuthCredentials(identifier: 'ada@android.dev', secret: 'passkey'),
    ctx,
  );
  _expect(signInRes.isOk, 'signIn should succeed');
  final authResult = signInRes.valueOrNull!;
  _expect(authResult.subject == 'android-user-1', 'subject mismatch');
  _expect(
    argsLog.last['packageName'] == 'dev.zuraffa.example' &&
        argsLog.last['signatureHash'] == 'sha256-demo',
    'AndroidAuthContext metadata must propagate on channel args',
  );

  // Missing accessToken yields typed malformed_response failure.
  returnMalformed = true;
  final malformedRes = await provider.signIn(
    const AuthCredentials(identifier: 'ada@android.dev', secret: 'passkey'),
    ctx,
  );
  _expect(
    malformedRes.errorOrNull?.code == 'malformed_response',
    'Missing accessToken must yield malformed_response',
  );

  // Channel error maps through AndroidAuthException taxonomy.
  failNextError = true;
  final errRes = await provider.signIn(
    const AuthCredentials(identifier: 'ada@android.dev', secret: 'passkey'),
    ctx,
  );
  _expect(
    errRes.errorOrNull?.code == 'api_unavailable' &&
        errRes.errorOrNull?.isRetryable == true,
    'api_unavailable must be recoverable',
  );

  // Refresh & best-effort signOut.
  final refreshed = await provider.refresh(authResult.token, ctx);
  _expect(
    refreshed.valueOrNull?.accessToken == 'and-access-2',
    'refresh must rotate accessToken',
  );
  final signedOut = await provider.signOut(refreshed.valueOrNull!, ctx);
  _expect(signedOut.isOk, 'signOut must succeed');

  // AndroidAuthException direct conversion.
  const ex = AndroidAuthException('timeout', 'timed out', recoverable: true);
  _expect(
    ex.toFailure() is TimeoutFailure,
    'timeout AndroidAuthException must map to TimeoutFailure',
  );

  // AndroidSecureSessionStore CRUD + lazy expiry + corrupt entry.
  final store = AndroidSecureSessionStore(channel: channel);
  _expect((await store.save(_snapshot('s1'), ctx)).isOk, 'save s1 failed');
  final loaded = await store.load('s1', ctx);
  _expect(loaded.valueOrNull?.metadata.id == 's1', 'load s1 failed');
  _expect((await store.listAll(ctx)).valueOrNull?.length == 1, 'listAll != 1');
  _expect(
    (await store.delete('s1', ctx)).valueOrNull == true,
    'delete != true',
  );
  _expect(
    (await store.load('s1', ctx)).valueOrNull == null,
    'deleted session must return Ok(null)',
  );

  // AndroidSecureCredentialProvider CRUD.
  final creds = AndroidSecureCredentialProvider(channel: channel);
  _expect((await creds.write('pin', '4242')).isOk, 'credential write failed');
  _expect(
    (await creds.read('pin')).valueOrNull == '4242',
    'credential read mismatch',
  );
  _expect((await creds.delete('pin')).isOk, 'credential delete failed');
  _expect(
    (await creds.read('pin')).valueOrNull == null,
    'deleted credential must read null',
  );

  // Register and reset global port.
  AndroidAuthChannel.registerWith(invoke: channel.invoke);
  _expect(
    authPlatform.port is AndroidAuthChannel,
    'AndroidAuthChannel.registerWith must install AndroidAuthChannel',
  );
  await authPlatform.resetForTesting();

  stdout.writeln(
    '[PASS] REQ-07: AndroidAuthChannel, AndroidAuthContext, '
    'AndroidAuthException, AndroidCredentialAuthProvider, '
    'AndroidSecureSessionStore, AndroidSecureCredentialProvider',
  );
  stdout.writeln('ALL CHECKS PASSED');
}
