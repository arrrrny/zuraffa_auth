import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart' as core_auth;
import 'package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart' as fb_auth;
import 'package:zuraffa_auth_firebase_example/main.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('REQ-10a: FirebaseAuthChannel, FirebasePluginsGateway, and '
      're-export parity offline', () async {
    // 1. Re-export identity parity with zuraffa_auth.
    expect(
      identical(
        fb_auth.CredentialStreamProvider,
        core_auth.CredentialStreamProvider,
      ),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthGateway, core_auth.FirebaseAuthGateway),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthProvider, core_auth.FirebaseAuthProvider),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthException, core_auth.FirebaseAuthException),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseSignInMethod, core_auth.FirebaseSignInMethod),
      isTrue,
    );

    // 2. FirebasePluginsGateway.protocolCode works without Firebase.initializeApp().
    expect(
      fb_auth.FirebasePluginsGateway.protocolCode(StateError('boom')),
      'provider_error',
    );
    expect(
      fb_auth.FirebasePluginsGateway.protocolCode(
        const fb_auth.FirebaseAuthException('custom', 'msg'),
      ),
      'provider_error',
    );

    // 3. FirebaseAuthChannel call/events/errors/registerWith offline.
    final events = StreamController<Object?>.broadcast();
    final channel = fb_auth.FirebaseAuthChannel(
      invoke: (method, args) => switch (method) {
        'signInAnonymously' => <String, Object?>{
          'uid': 'anon-1',
          'idToken': 'tok-1',
        },
        'errorCase' => <String, Object?>{
          'error': <String, Object?>{
            'code': 'network_request_failed',
            'message': 'offline',
          },
        },
        _ => <String, Object?>{'ok': true},
      },
      listen: (method, args) => events.stream,
    );

    final okRes = await channel.call(
      'signInAnonymously',
      const <String, Object?>{},
    );
    expect(okRes.valueOrNull?['uid'], 'anon-1');

    final errRes = await channel.call('errorCase', const <String, Object?>{});
    expect(errRes.errorOrNull, isA<NetworkFailure>());
    expect(errRes.errorOrNull?.code, 'network_request_failed');

    final received = <Object?>[];
    final errors = <Object>[];
    final sub = channel
        .events('credentialChanges', const <String, Object?>{})
        .listen(received.add, onError: errors.add);
    events
      ..add(<String, Object?>{'uid': 'u-1', 'idToken': 'id-1'})
      ..add(null)
      ..add('malformed');
    await Future<void>.delayed(Duration.zero);
    expect(received, [
      <String, Object?>{'uid': 'u-1', 'idToken': 'id-1'},
      null,
    ]);
    expect(errors.single, isA<AppFailure>());
    await sub.cancel();
    await events.close();

    fb_auth.FirebaseAuthChannel.registerWith(
      invoke: channel.invoke,
      listen: channel.listen,
    );
    expect(authPlatform.port, isA<fb_auth.FirebaseAuthChannel>());
    await authPlatform.resetForTesting();
  });

  testWidgets(
    'REQ-10b: Firebase widget app exercises all 3 providers offline',
    (tester) async {
      await tester.pumpWidget(const ZuraffaAuthFirebaseExampleApp());
      expect(find.text('Signed out'), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-anon')));
      await tester.pumpAndSettle();
      expect(find.text('Signed in as anon-demo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-google')));
      await tester.pumpAndSettle();
      expect(find.text('Signed in as google-demo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-apple')));
      await tester.pumpAndSettle();
      expect(find.text('Signed in as apple-demo'), findsOneWidget);

      // ignore: avoid_print
      print(
        '[PASS] REQ-10: FirebaseAuthChannel, FirebasePluginsGateway, '
        're-export parity',
      );
      // ignore: avoid_print
      print('ALL CHECKS PASSED');
    },
  );
}
