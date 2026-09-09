import 'dart:convert';

import 'package:zuraffa_session/zuraffa_session.dart';

import 'ios_auth_channel.dart';
import 'ios_auth_exception.dart';
import 'ios_keychain_policy.dart';

/// The Keychain session store: `PortableSession` JSON envelopes held in the
/// platform keychain through the injected [IosAuthChannel], every write
/// carrying the declared accessibility [policy]. Satisfies the
/// `SessionPort` contract — a corrupted payload reads as signed-out, never
/// throws.
class IosKeychainSessionStore implements SessionPort {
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
  Future<void> save(PortableSession session) async {
    _requireKnownPolicy();
    await channel.call('secureWrite', {
      'key': '$servicePrefix${session.id}',
      'value': jsonEncode(session.toJson()),
      'accessibility': policy.value,
    });
  }

  @override
  Future<PortableSession?> load(String id) async {
    final payload = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
    });
    final value = payload?['value'];
    if (value is! String) return null;
    try {
      return PortableSession.fromJson(jsonDecode(value) as Map<String, dynamic>);
    } catch (_) {
      // SessionPort contract (FR-009 of zuraffa_session): a corrupt session
      // reports as not-found, never crashes.
      return null;
    }
  }

  @override
  Future<List<PortableSession>> list() async {
    final payload = await channel.call('secureKeys', {'prefix': servicePrefix});
    final keys = (payload?['keys'] as List?) ?? const [];
    final sessions = <PortableSession>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(servicePrefix)) continue;
      final session = await load(name.substring(servicePrefix.length));
      if (session != null) sessions.add(session);
    }
    return sessions;
  }

  @override
  Future<bool> delete(String id) async {
    final payload = await channel.call('secureDelete', {
      'key': '$servicePrefix$id',
    });
    return payload?['deleted'] == true;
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
      );
    }
  }
}
