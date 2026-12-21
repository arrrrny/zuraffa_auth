import 'dart:convert';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'android_auth_channel.dart';

/// The encrypted session store: `SessionSnapshot` JSON envelopes held in
/// platform-encrypted storage (EncryptedSharedPreferences-shaped) through
/// the injected [AndroidAuthChannel]. Satisfies the zuraffa_session v8
/// [SessionStorePort] contract: a channel/storage error is surfaced as an
/// `Err` (never silently "signed out"), an absent or expired session reads as
/// `Ok(null)`, and a present-but-unreadable one is a typed
/// `session.corrupt` failure.
class AndroidSecureSessionStore implements SessionStorePort {
  static const String keyPrefix = 'auth-session:';

  final AndroidAuthChannel channel;

  const AndroidSecureSessionStore({required this.channel});

  @override
  Future<Result<void, AppFailure>> save(
    SessionSnapshot snapshot,
    ZfaContext context,
  ) => _guard(context, () async {
    final result = await channel.call('secureWrite', {
      'key': '$keyPrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toWire()),
    });
    if (result.isErr) throw result.errorOrNull!;
  });

  @override
  Future<Result<SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext context,
  ) => _guard<SessionSnapshot?>(context, () async {
    final result = await channel.call('secureRead', {'key': '$keyPrefix$id'});
    // A transport/storage denial is not "signed out": surface it instead of
    // letting the caller mistake it for an absent session.
    if (result.isErr) throw result.errorOrNull!;
    final value = result.valueOrNull?['value'];
    if (value is! String) return null;
    final SessionSnapshot snapshot;
    try {
      snapshot = SessionSnapshot.fromWire(
        jsonDecode(value) as Map<String, Object?>,
      ).getOrThrow();
    } on Object {
      // A present but unreadable entry is a typed failure, never a crash.
      throw SessionFailures.corrupt(id);
    }
    // Lazy expiry: an expired session reads as not-found.
    return snapshot.metadata.isExpired() ? null : snapshot;
  });

  @override
  Future<Result<List<SessionSnapshot>, AppFailure>> listAll(
    ZfaContext context,
  ) => _guard(context, () async {
    final result = await channel.call('secureKeys', {'prefix': keyPrefix});
    if (result.isErr) throw result.errorOrNull!;
    final keys = (result.valueOrNull?['keys'] as List?) ?? const [];
    final sessions = <SessionSnapshot>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(keyPrefix)) continue;
      // Expired and corrupt entries are skipped, never fatal for the listing.
      final session = (await load(
        name.substring(keyPrefix.length),
        context,
      )).valueOrNull;
      if (session != null) sessions.add(session);
    }
    return sessions;
  });

  @override
  Future<Result<bool, AppFailure>> delete(String id, ZfaContext context) =>
      _guard(context, () async {
        final result = await channel.call('secureDelete', {
          'key': '$keyPrefix$id',
        });
        if (result.isErr) throw result.errorOrNull!;
        return result.valueOrNull?['deleted'] == true;
      });
}

/// Runs [body] under a cooperative cancellation checkpoint and normalizes the
/// outcome into a [Result] (the zuraffa_session v8 store contract): a
/// cancelled context or a typed [AppFailure] raised inside is an `Err`.
Future<Result<T, AppFailure>> _guard<T>(
  ZfaContext context,
  Future<T> Function() body,
) async {
  try {
    context.throwIfCancelled();
    return Ok<T, AppFailure>(await body());
  } on ZfaContextAbortedException catch (aborted) {
    return Err<T, AppFailure>(aborted.failure);
  } on AppFailure catch (failure) {
    return Err<T, AppFailure>(failure);
  }
}
