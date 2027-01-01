import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void main() {
  runApp(const ZuraffaAuthFirebaseExampleApp());
}

/// Interactive offline demo showcasing [FirebaseAuthChannel] and
/// [FirebaseAuthProvider] without requiring `Firebase.initializeApp()`.
class ZuraffaAuthFirebaseExampleApp extends StatefulWidget {
  const ZuraffaAuthFirebaseExampleApp({super.key});

  @override
  State<ZuraffaAuthFirebaseExampleApp> createState() =>
      _ZuraffaAuthFirebaseExampleAppState();
}

class _ZuraffaAuthFirebaseExampleAppState
    extends State<ZuraffaAuthFirebaseExampleApp> {
  final _events = StreamController<Object?>.broadcast();
  late final FirebaseAuthChannel _channel;
  late final AuthService _auth;
  String _status = 'Signed out';

  @override
  void initState() {
    super.initState();
    _channel = FirebaseAuthChannel(
      invoke: (method, args) => switch (method) {
        'signInAnonymously' => <String, Object?>{
          'uid': 'anon-demo',
          'idToken': 'anon-id-token',
        },
        'signInWithGoogle' => <String, Object?>{
          'uid': 'google-demo',
          'idToken': 'google-id-token',
          'email': 'ada@example.dev',
          'displayName': 'Ada Lovelace',
        },
        'signInWithApple' => <String, Object?>{
          'uid': 'apple-demo',
          'idToken': 'apple-id-token',
          'email': 'ada@icloud.dev',
        },
        'refreshToken' => <String, Object?>{'idToken': 'refreshed-id-token'},
        'signOut' => <String, Object?>{'signedOut': true},
        _ => <String, Object?>{
          'error': <String, Object?>{
            'code': 'unknown_method',
            'message': 'Unsupported method: $method',
          },
        },
      },
      listen: (method, args) => _events.stream,
    );
    _auth = AuthService(
      providers: [
        FirebaseAuthProvider(gateway: _channel),
        FirebaseAuthProvider(
          gateway: _channel,
          method: FirebaseSignInMethod.google,
        ),
        FirebaseAuthProvider(
          gateway: _channel,
          method: FirebaseSignInMethod.apple,
        ),
      ],
    );
  }

  Future<void> _signIn(String providerId) async {
    final res = await _auth.signIn(
      providerId,
      const AuthCredentials(identifier: '', secret: ''),
      ZfaContext.root(),
    );
    setState(() {
      _status = res.fold(
        (session) => 'Signed in as ${session.identity.subject}',
        (failure) => 'Error: ${failure.code}',
      );
    });
  }

  @override
  void dispose() {
    unawaited(_events.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('zuraffa_auth_firebase example')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_status, key: const Key('firebase-status')),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: const Key('btn-anon'),
                    onPressed: () => _signIn('firebase-anonymous'),
                    child: const Text('Anonymous'),
                  ),
                  OutlinedButton(
                    key: const Key('btn-google'),
                    onPressed: () => _signIn('firebase-google'),
                    child: const Text('Google'),
                  ),
                  OutlinedButton(
                    key: const Key('btn-apple'),
                    onPressed: () => _signIn('firebase-apple'),
                    child: const Text('Apple'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
