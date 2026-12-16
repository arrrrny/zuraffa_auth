import 'dart:async';
import 'dart:convert';

import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// `ZfaTokenRefresher` wiring (zuraffa_core#346): concurrent 401 refreshes
/// share ONE mint, a successful mint is persisted, a failed one is shared and
/// retried later, and the mint answers the typed failure vocabulary.
void main() {
  late _GatedProvider provider;
  late _MemorySessions store;
  late AuthService auth;
  final context = ZfaContext.root();

  setUp(() {
    provider = _GatedProvider();
    store = _MemorySessions();
    auth = AuthService(
      providers: [provider],
      sessions: store,
      now: () => 1_000_000,
    );
  });

  Future<void> signIn() async {
    final result = await auth.signIn(
      'kimi',
      const AuthCredentials(identifier: 'ada', secret: 'pw'),
      context,
    );
    expect(result.isOk, isTrue, reason: '${result.errorOrNull}');
  }

  test('R1: concurrent refreshes share ONE mint (single-flight)', () async {
    await signIn();
    provider.gate = Completer<void>();

    final refresher = auth.refresherFor('kimi', context);
    final first = refresher.refresh();
    final second = refresher.refresh();

    provider.gate!.complete();
    final results = await Future.wait<Result<String, AppFailure>>([
      first,
      second,
    ]);

    expect(results.every((result) => result.isOk), isTrue);
    expect(provider.refreshCalls, 1);
  });

  test('R2: a successful mint persists the session and answers the new '
      'access token', () async {
    await signIn();
    final refresher = auth.refresherFor('kimi', context);

    final result = await refresher.refresh();

    expect(result.valueOrNull, 'access-2');
    final stored = (await store.listAll(ctx: context)).single;
    final json =
        jsonDecode(stored.credentials['authJson']!) as Map<String, dynamic>;
    expect((json['token'] as Map<String, dynamic>)['accessToken'], 'access-2');
  });

  test('R3: a failed mint is shared by joined callers, leaves the session, '
      'and a later refresh retries', () async {
    await signIn();
    provider.refreshError = AuthFailures.refreshFailed('kimi');
    final refresher = auth.refresherFor('kimi', context);

    final first = refresher.refresh();
    final second = refresher.refresh();
    final failures = await Future.wait<Result<String, AppFailure>>([
      first,
      second,
    ]);
    expect(
      failures.map((result) => result.errorOrNull!.code),
      everyElement('refresh_failed'),
    );
    expect(provider.refreshCalls, 1);
    // The stale session survives a failed refresh.
    final stored = (await store.listAll(ctx: context)).single;
    final json =
        jsonDecode(stored.credentials['authJson']!) as Map<String, dynamic>;
    expect((json['token'] as Map<String, dynamic>)['accessToken'], 'access-1');

    provider.refreshError = null;
    final retried = await refresher.refresh();
    expect(retried.valueOrNull, 'access-3');
    expect(provider.refreshCalls, 2);
  });

  test('R4: no session answers not_signed_in', () async {
    final result = await auth.refresherFor('kimi', context).refresh();
    expect(result.errorOrNull!.code, 'not_signed_in');
    expect(provider.refreshCalls, 0);
  });

  test('R5: an unregistered provider answers unknown_provider', () async {
    await signIn();
    final result = await auth.refresherFor('github', context).refresh();
    expect(result.errorOrNull!.code, 'unknown_provider');
  });
}

final class _GatedProvider extends AuthProvider {
  @override
  String get id => 'kimi';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  int refreshCalls = 0;
  AppFailure? refreshError;
  Completer<void>? gate;

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  ) async => Ok(
    AuthResult(
      token: AuthToken.fromTrusted(
        accessToken: 'access-1',
        tokenType: 'Bearer',
        expiresAt: 2_000_000,
      ),
      subject: 'user-ada',
    ),
  );

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  ) async {
    refreshCalls += 1;
    final gate = this.gate;
    if (gate != null) await gate.future;
    final error = refreshError;
    if (error != null) return Err(error);
    return Ok(
      AuthToken.fromTrusted(
        accessToken: 'access-${refreshCalls + 1}',
        refreshToken: token.refreshToken,
        tokenType: token.tokenType,
        expiresAt: 2_000_000,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext context,
  ) async => const Ok<void, AppFailure>(null);
}

final class _MemorySessions implements SessionStorePort {
  final Map<String, SessionSnapshot> _sessions = {};

  @override
  Future<void> save(
    SessionSnapshot snapshot, {
    required ZfaContext ctx,
  }) async => _sessions[snapshot.metadata.id] = snapshot;

  @override
  Future<SessionSnapshot?> load(String id, {required ZfaContext ctx}) async =>
      _sessions[id];

  @override
  Future<List<SessionSnapshot>> listAll({required ZfaContext ctx}) async =>
      _sessions.values.toList(growable: false);

  @override
  Future<bool> delete(String id, {required ZfaContext ctx}) async =>
      _sessions.remove(id) != null;
}
