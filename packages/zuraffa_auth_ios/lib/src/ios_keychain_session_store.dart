import 'dart:convert';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'ios_auth_channel.dart';
import 'ios_auth_exception.dart';
import 'ios_keychain_policy.dart';

/// The Keychain session store: `SessionSnapshot` JSON envelopes held in the
/// platform keychain through the injected [IosAuthChannel], every write
/// carrying the declared accessibility [policy]. Satisfies the
/// zuraffa_session v8 [SessionStorePort] contract.
class IosKeychainSessionStore implements SessionStorePort {
  static const String servicePrefix = 'zuraffa-auth.session.';
  static const Set<String> knownPolicies = IosKeychainPolicy.knownValues;

  final IosAuthChannel channel;
  final IosKeychainPolicy policy;

  const IosKeychainSessionStore({
    required this.channel,
    this.policy = const IosKeychainPolicy.afterFirstUnlock(),
  });

  @override
  Future<Result<void, AppFailure>> save(
    SessionSnapshot snapshot,
    ZfaContext context,
  ) => _guard(context, () async {
    _requireKnownPolicy();
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toWire()),
      'accessibility': policy.value,
    });
    if (result.isErr) throw result.errorOrNull!;
  });

  @override
  Future<Result<SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext context,
  ) => _guard<SessionSnapshot?>(context, () async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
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
    ZfaContext context,
  ) => _guard(context, () async {
    final result = await channel.call('secureKeys', {'prefix': servicePrefix});
    if (result.isErr) throw result.errorOrNull!;
    final keys = (result.valueOrNull?['keys'] as List?) ?? const [];
    final sessions = <SessionSnapshot>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(servicePrefix)) continue;
      // Expired and corrupt entries are skipped, never fatal for the listing.
      final session = (await load(
        name.substring(servicePrefix.length),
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
          'key': '$servicePrefix$id',
        });
        if (result.isErr) throw result.errorOrNull!;
        return result.valueOrNull?['deleted'] == true;
      });

  /// FR-008: an unknown policy value surfaces as a typed non-recoverable
  /// `invalid_policy` at the first write — never silently coerced.
  void _requireKnownPolicy() {
    if (!knownPolicies.contains(policy.value)) {
      throw IosAuthException(
        'invalid_policy',
        '"${policy.value}" is not a known accessibility policy '
            '(known: ${knownPolicies.join(", ")})',
        recoverable: false,
      ).toFailure();
    }
  }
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
