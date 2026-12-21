import 'dart:convert';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';

/// The data-protection Keychain session store: `SessionSnapshot` JSON
/// envelopes held in the platform keychain through the injected
/// [MacosAuthChannel], every call carrying the declared [dataProtection]
/// flavor and every write partition-scoped to the context's bundleId.
/// Satisfies the zuraffa_session v8 [SessionStorePort] contract.
class MacosKeychainSessionStore implements SessionStorePort {
  static const String servicePrefix = 'zuraffa-auth.session.';

  final MacosAuthChannel channel;
  final MacosAuthContext context;
  final bool dataProtection;

  const MacosKeychainSessionStore({
    required this.channel,
    this.context = const MacosAuthContext(
      bundleId: 'unknown',
      teamId: 'unknown',
    ),
    this.dataProtection = true,
  });

  @override
  Future<Result<void, AppFailure>> save(
    SessionSnapshot snapshot,
    ZfaContext zfaContext,
  ) => _guard(zfaContext, () async {
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toWire()),
      ..._flavorArgs,
      'partitions': [context.bundleId],
    });
    if (result.isErr) throw result.errorOrNull!;
  });

  @override
  Future<Result<SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext zfaContext,
  ) => _guard<SessionSnapshot?>(zfaContext, () async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
      ..._flavorArgs,
    });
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
    ZfaContext zfaContext,
  ) => _guard(zfaContext, () async {
    final result = await channel.call('secureKeys', {
      'prefix': servicePrefix,
      ..._flavorArgs,
    });
    if (result.isErr) throw result.errorOrNull!;
    final keys = (result.valueOrNull?['keys'] as List?) ?? const [];
    final sessions = <SessionSnapshot>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(servicePrefix)) continue;
      // Expired and corrupt entries are skipped, never fatal for the listing.
      final session = (await load(
        name.substring(servicePrefix.length),
        zfaContext,
      )).valueOrNull;
      if (session != null) sessions.add(session);
    }
    return sessions;
  });

  @override
  Future<Result<bool, AppFailure>> delete(String id, ZfaContext zfaContext) =>
      _guard(zfaContext, () async {
        final result = await channel.call('secureDelete', {
          'key': '$servicePrefix$id',
          ..._flavorArgs,
        });
        if (result.isErr) throw result.errorOrNull!;
        return result.valueOrNull?['deleted'] == true;
      });

  /// FR-008: the declared keychain flavor travels on every call.
  Map<String, Object?> get _flavorArgs => {'dataProtection': dataProtection};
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
