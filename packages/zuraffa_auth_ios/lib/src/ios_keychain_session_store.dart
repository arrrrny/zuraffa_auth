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
  static const Set<String> knownPolicies = {
    'whenUnlocked',
    'afterFirstUnlock',
    'always',
  };

  final IosAuthChannel channel;
  final IosKeychainPolicy policy;

  const IosKeychainSessionStore({
    required this.channel,
    this.policy = const IosKeychainPolicy.afterFirstUnlock(),
  });

  @override
  Future<void> save(SessionSnapshot snapshot, {required ZfaContext ctx}) async {
    _requireKnownPolicy();
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toSecureJson()),
      'accessibility': policy.value,
    });
    if (result.isErr) throw result.errorOrNull!;
  }

  @override
  Future<SessionSnapshot?> load(String id, {required ZfaContext ctx}) async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
    });
    // A transport/storage denial is not "signed out": surface it instead of
    // letting the caller mistake it for an absent session.
    if (result.isErr) throw result.errorOrNull!;
    final value = result.valueOrNull?['value'];
    if (value is! String) return null;
    try {
      return SessionSnapshot.fromSecureJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
    } catch (_) {
      // An unreadable persisted session reports as not-found, never crashes.
      return null;
    }
  }

  @override
  Future<List<SessionSnapshot>> listAll({required ZfaContext ctx}) async {
    final result = await channel.call('secureKeys', {'prefix': servicePrefix});
    if (result.isErr) throw result.errorOrNull!;
    final keys = (result.valueOrNull?['keys'] as List?) ?? const [];
    final sessions = <SessionSnapshot>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(servicePrefix)) continue;
      final session = await load(
        name.substring(servicePrefix.length),
        ctx: ctx,
      );
      if (session != null) sessions.add(session);
    }
    return sessions;
  }

  @override
  Future<bool> delete(String id, {required ZfaContext ctx}) async {
    final result = await channel.call('secureDelete', {
      'key': '$servicePrefix$id',
    });
    if (result.isErr) throw result.errorOrNull!;
    return result.valueOrNull?['deleted'] == true;
  }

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
