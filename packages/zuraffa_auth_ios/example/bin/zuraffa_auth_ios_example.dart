import 'dart:io';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_ios/zuraffa_auth_ios.dart';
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
    profileId: 'ios',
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
  var failBiometry = false;

  final channel = IosAuthChannel(
    invoke: (method, args) {
      argsLog.add(Map<String, Object?>.of(args));
      if (failBiometry) {
        failBiometry = false;
        return <String, Object?>{
          'error': <String, Object?>{
            'code': 'biometry_lockout',
            'message': 'too many attempts',
          },
        };
      }
      switch (method) {
        case 'authorize':
          return <String, Object?>{
            'accessToken': 'ios-access-1',
            'refreshToken': 'ios-refresh-1',
            'tokenType': 'Bearer',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
            'subject': 'ios-user-1',
            'displayName': 'Ada iOS',
            'email': 'ada@ios.dev',
          };
        case 'refreshCredential':
          return <String, Object?>{
            'accessToken': 'ios-access-2',
            'refreshToken': 'ios-refresh-2',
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
          return <String, Object?>{
            'deleted': kv.remove(args['key'] as String) != null,
          };
        default:
          throw StateError('Unexpected method: $method');
      }
    },
  );

  // IosAuthContext + IosCredentialAuthProvider
  const iosContext = IosAuthContext(
    bundleId: 'dev.zuraffa.example',
    teamId: 'TEAM1234',
  );
  final provider = IosCredentialAuthProvider(
    channel: channel,
    context: iosContext,
  );
  _expect(
    provider.id == IosCredentialAuthProvider.defaultId,
    'Default iOS provider id mismatch',
  );
  final signedIn = await provider.signIn(
    const AuthCredentials(identifier: 'ada@ios.dev', secret: 'apple'),
    ctx,
  );
  _expect(signedIn.isOk, 'iOS signIn should succeed');
  _expect(
    argsLog.last['bundleId'] == 'dev.zuraffa.example' &&
        argsLog.last['teamId'] == 'TEAM1234',
    'IosAuthContext metadata must propagate',
  );

  // IosAuthException taxonomy via channel error.
  failBiometry = true;
  final bioErr = await provider.signIn(
    const AuthCredentials(identifier: 'ada@ios.dev', secret: 'apple'),
    ctx,
  );
  _expect(
    bioErr.errorOrNull is PolicyDeniedFailure &&
        bioErr.errorOrNull?.code == 'biometry_lockout',
    'biometry_lockout must map to PolicyDeniedFailure',
  );

  final refreshed = await provider.refresh(signedIn.valueOrNull!.token, ctx);
  _expect(
    refreshed.valueOrNull?.accessToken == 'ios-access-2',
    'iOS refresh must rotate accessToken',
  );
  _expect(
    (await provider.signOut(refreshed.valueOrNull!, ctx)).isOk,
    'iOS signOut must succeed',
  );

  // IosKeychainPolicy + IosKeychainSessionStore.
  const policies = [
    IosKeychainPolicy.whenUnlocked(),
    IosKeychainPolicy.afterFirstUnlock(),
    IosKeychainPolicy.always(),
  ];
  for (final policy in policies) {
    _expect(policy.isKnown, '${policy.value} should be known');
    final store = IosKeychainSessionStore(channel: channel, policy: policy);
    _expect(
      (await store.save(_snapshot('ios-${policy.value}'), ctx)).isOk,
      'save for ${policy.value} failed',
    );
    _expect(
      argsLog.last['accessibility'] == policy.value,
      'accessibility must match ${policy.value}',
    );
  }

  // Unknown policy rejected with typed invalid_policy.
  const badPolicy = IosKeychainPolicy.custom('bogusPolicy');
  _expect(!badPolicy.isKnown, 'custom bogus policy should be unknown');
  final badStore = IosKeychainSessionStore(channel: channel, policy: badPolicy);
  final badSave = await badStore.save(_snapshot('bad'), ctx);
  _expect(
    badSave.errorOrNull?.code == 'invalid_policy',
    'Unknown policy must fail with invalid_policy',
  );

  // Read absent key returns Ok(null), delete cleans up.
  final store = IosKeychainSessionStore(channel: channel);
  _expect(
    (await store.load('missing', ctx)).isOk &&
        (await store.load('missing', ctx)).valueOrNull == null,
    'Missing Keychain item must return Ok(null)',
  );
  _expect(
    (await store.delete('ios-whenUnlocked', ctx)).valueOrNull == true,
    'delete should return true',
  );

  // IosSecureCredentialProvider with known and unknown policies.
  final creds = IosSecureCredentialProvider(
    channel: channel,
    policy: const IosKeychainPolicy.whenUnlocked(),
  );
  _expect((await creds.write('tok', 'secret')).isOk, 'cred write failed');
  _expect(
    argsLog.last['accessibility'] == 'whenUnlocked',
    'cred write must send accessibility',
  );
  _expect((await creds.read('tok')).valueOrNull == 'secret', 'read mismatch');
  _expect((await creds.delete('tok')).isOk, 'cred delete failed');

  final badCreds = IosSecureCredentialProvider(
    channel: channel,
    policy: badPolicy,
  );
  _expect(
    (await badCreds.write('tok', 'secret')).errorOrNull?.code ==
        'invalid_policy',
    'bad cred policy must fail with invalid_policy',
  );

  // Direct exception conversion check.
  const ex = IosAuthException('user_cancelled', 'cancelled', recoverable: true);
  _expect(
    ex.toFailure() is CancelledFailure,
    'user_cancelled must map to CancelledFailure',
  );

  IosAuthChannel.registerWith(invoke: channel.invoke);
  _expect(
    authPlatform.port is IosAuthChannel,
    'IosAuthChannel.registerWith must install IosAuthChannel',
  );
  await authPlatform.resetForTesting();

  stdout.writeln(
    '[PASS] REQ-08: IosAuthChannel, IosAuthContext, IosAuthException, '
    'IosCredentialAuthProvider, IosKeychainPolicy, IosKeychainSessionStore, '
    'IosSecureCredentialProvider',
  );
  stdout.writeln('ALL CHECKS PASSED');
}
