// The zuraffa_auth example: every plugin operation, wired end to end,
// on android, ios and macos.
//
// The composition root builds an [AuthService] with a demo [AuthProvider]
// and a PERSISTENT [SessionStorePort] — kill the app and re-launch:
// [AuthService.restore] brings the session back. The panels exercise:
// signIn (invalid-credentials path included), the session card (identity +
// token + expiry), restore, refreshNow (the token rotates), and signOut.
// Failures surface verbatim in the banner.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // HOME is the app sandbox on iOS/macOS — no path_provider needed (its
  // foundation layer drags in the objective_c native-assets hook).
  final home = Directory(Platform.environment['HOME'] ?? '.');
  final auth = AuthService(
    providers: [DemoAuthProvider()],
    // REAL persistence: the session survives app restarts.
    sessions: _JsonFileSessionStore(home),
  );
  runApp(ZuraffaAuthExampleApp(initialService: auth));
}

/// A working identity provider: secret `password` signs in, anything
/// else is rejected with the package's invalidCredentials error; the
/// refresh token rotates the access token.
class DemoAuthProvider implements AuthProvider {
  @override
  String get id => 'demo';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  int _issued = 0;

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  ) async {
    if (credentials.secret != 'password') {
      return Err(AuthFailures.invalidCredentials(id));
    }
    _issued++;
    return Ok(
      AuthResult(
        token: AuthToken.fromTrusted(
          accessToken: 'demo-access-$_issued',
          refreshToken: 'demo-refresh-$_issued',
          tokenType: 'Bearer',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
        ),
        subject: credentials.identifier,
        displayName: credentials.identifier,
        email: credentials.identifier.contains('@')
            ? credentials.identifier
            : null,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext context,
  ) async => const Ok<void, AppFailure>(null);

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  ) async {
    if (token.refreshToken == null) {
      return Err(AuthFailures.refreshFailed(id));
    }
    _issued++;
    return Ok(
      AuthToken.fromTrusted(
        accessToken: 'demo-access-$_issued',
        refreshToken: token.refreshToken,
        tokenType: 'Bearer',
        expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
      ),
    );
  }
}

class ZuraffaAuthExampleApp extends StatelessWidget {
  const ZuraffaAuthExampleApp({super.key, this.initialService});

  final AuthService? initialService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zuraffa_auth example',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF7B61FF),
        useMaterial3: true,
      ),
      home: AuthPage(service: initialService),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.service});

  final AuthService? service;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  late AuthService _auth;
  final _ctx = ZfaContext.root();
  AuthSession? _session;
  String? _error;
  final _identifier = TextEditingController(text: 'ada@example.dev');
  final _secret = TextEditingController(text: 'password');

  @override
  void initState() {
    super.initState();
    _auth = widget.service ?? AuthService(providers: [DemoAuthProvider()]);
    _restore();
  }

  void _showFailure(AppFailure? failure) {
    if (failure == null) return;
    setState(() => _error = '${failure.code}: ${failure.message}');
  }

  Future<void> _restore() async {
    setState(() => _error = null);
    final result = await _auth.restore(_ctx);
    _showFailure(result.errorOrNull);
    if (result.isOk) setState(() => _session = result.valueOrNull);
  }

  Future<void> _signIn() async {
    setState(() => _error = null);
    final result = await _auth.signIn(
      'demo',
      AuthCredentials(
        identifier: _identifier.text.trim(),
        secret: _secret.text,
      ),
      _ctx,
    );
    _showFailure(result.errorOrNull);
    if (result.isOk) setState(() => _session = result.valueOrNull);
  }

  Future<void> _refreshNow() async {
    setState(() => _error = null);
    final result = await _auth.refreshNow(_ctx);
    _showFailure(result.errorOrNull);
    if (result.isOk) setState(() => _session = result.valueOrNull);
  }

  Future<void> _signOut() async {
    setState(() => _error = null);
    final result = await _auth.signOut(_ctx);
    _showFailure(result.errorOrNull);
    if (result.isOk) setState(() => _session = null);
  }

  @override
  void dispose() {
    _identifier.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: const Text('zuraffa_auth')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, key: const Key('error-banner')),
              ),
            ),
          if (session == null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sign in (provider: demo)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('field-identifier'),
                      controller: _identifier,
                      decoration: const InputDecoration(
                        labelText: 'identifier (email or username)',
                      ),
                    ),
                    TextField(
                      key: const Key('field-secret'),
                      controller: _secret,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: "secret (try 'password', or anything else)",
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const Key('sign-in'),
                      onPressed: _signIn,
                      child: const Text('signIn'),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                key: const Key('restore'),
                leading: const Icon(Icons.restore),
                title: const Text('restore'),
                subtitle: const Text(
                  're-read the persisted session (restart the app to see it survive)',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _restore,
                ),
              ),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  key: const Key('session-card'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Session',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text('subject: ${session.identity.subject}'),
                    Text('displayName: ${session.identity.displayName}'),
                    if (session.identity.email != null)
                      Text('email: ${session.identity.email}'),
                    Text('provider: ${session.identity.provider.name}'),
                    Text('access token: ${session.token.accessToken}'),
                    Text(
                      'expires: ${DateTime.fromMillisecondsSinceEpoch(session.token.expiresAt ?? 0)}',
                    ),
                  ],
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('refresh-now'),
                  onPressed: _refreshNow,
                  child: const Text('refreshNow'),
                ),
                OutlinedButton(
                  key: const Key('restore'),
                  onPressed: _restore,
                  child: const Text('restore'),
                ),
                FilledButton(
                  key: const Key('sign-out'),
                  onPressed: _signOut,
                  child: const Text('signOut'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Demo persistence: the secure-store seam of the example, backed by a
/// plaintext JSON file under the app sandbox. A real app implements
/// [SessionStorePort] over the platform keystore.
class _JsonFileSessionStore implements SessionStorePort {
  _JsonFileSessionStore(this.root);

  final Directory root;

  Directory get _dir => Directory('${root.path}/demo-sessions');
  File _fileFor(String id) => File('${_dir.path}/$id.json');

  /// The one typed failure for an IO error: the port promises a [Result],
  /// so no raw [FileSystemException] crosses this boundary.
  AppFailure _ioFailure(Object error) => AppFailure.storage(
    message: 'The demo session store could not reach its files: $error',
    code: SessionFailures.backendCode,
  );

  @override
  Future<Result<void, AppFailure>> save(
    SessionSnapshot snapshot,
    ZfaContext context,
  ) async {
    context.cancellation.throwIfCancelled();
    try {
      await _dir.create(recursive: true);
      await _fileFor(snapshot.metadata.id)
          .writeAsString(jsonEncode(snapshot.toWire()), flush: true);
      return const Ok<void, AppFailure>(null);
    } on FileSystemException catch (error) {
      return Err(_ioFailure(error));
    }
  }

  @override
  Future<Result<SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext context,
  ) async {
    context.cancellation.throwIfCancelled();
    try {
      final file = _fileFor(id);
      if (!await file.exists()) {
        return const Ok<SessionSnapshot?, AppFailure>(null);
      }
      return Ok<SessionSnapshot?, AppFailure>(
        SessionSnapshot.fromWire(
          jsonDecode(await file.readAsString()) as Map<String, Object?>,
        ).getOrThrow(),
      );
    } on FileSystemException catch (error) {
      return Err(_ioFailure(error));
    } catch (_) {
      // A malformed payload can fail as a cast/type error as well as a
      // FormatException: the store's contract is one typed corrupt failure.
      return Err(SessionFailures.corrupt(id));
    }
  }

  @override
  Future<Result<bool, AppFailure>> delete(String id, ZfaContext context) async {
    context.cancellation.throwIfCancelled();
    try {
      final file = _fileFor(id);
      if (!await file.exists()) return const Ok<bool, AppFailure>(false);
      await file.delete();
      return const Ok<bool, AppFailure>(true);
    } on FileSystemException catch (error) {
      return Err(_ioFailure(error));
    }
  }

  @override
  Future<Result<List<SessionSnapshot>, AppFailure>> listAll(
    ZfaContext context,
  ) async {
    context.cancellation.throwIfCancelled();
    try {
      if (!await _dir.exists()) {
        return const Ok<List<SessionSnapshot>, AppFailure>([]);
      }
      final snapshots = <SessionSnapshot>[];
      await for (final entry in _dir.list()) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        final name = entry.uri.pathSegments.last;
        final id = name.substring(0, name.length - '.json'.length);
        final loaded = await load(id, context);
        if (loaded.isErr) return Err(loaded.errorOrNull!);
        final snapshot = loaded.valueOrNull;
        if (snapshot != null) snapshots.add(snapshot);
      }
      return Ok<List<SessionSnapshot>, AppFailure>(snapshots);
    } on FileSystemException catch (error) {
      return Err(_ioFailure(error));
    }
  }
}
