import 'dart:convert';

import 'package:zuraffa_session/zuraffa_session.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';

/// The data-protection Keychain session store: `PortableSession` JSON
/// envelopes held in the platform keychain through the injected
/// [MacosAuthChannel], every call carrying the declared [dataProtection]
/// flavor and every write partition-scoped to the context's bundleId.
/// Satisfies the `SessionPort` contract — a corrupted payload reads as
/// signed-out, never throws.
class MacosKeychainSessionStore implements SessionPort {
  static const String servicePrefix = 'zuraffa-auth.session.';

  final MacosAuthChannel channel;
  final MacosAuthContext context;
  final bool dataProtection;

  const MacosKeychainSessionStore({
    required this.channel,
    this.context = const MacosAuthContext(bundleId: 'unknown', teamId: 'unknown'),
    this.dataProtection = true,
  });

  @override
  Future<void> save(PortableSession session) async {
    await channel.call('secureWrite', {
      'key': '$servicePrefix${session.id}',
      'value': jsonEncode(session.toJson()),
      ..._flavorArgs,
      'partitions': [context.bundleId],
    });
  }

  @override
  Future<PortableSession?> load(String id) async {
    final payload = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
      ..._flavorArgs,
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
    final payload = await channel.call('secureKeys', {
      'prefix': servicePrefix,
      ..._flavorArgs,
    });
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
      ..._flavorArgs,
    });
    return payload?['deleted'] == true;
  }

  /// FR-008: the declared keychain flavor travels on every call.
  Map<String, Object?> get _flavorArgs => {'dataProtection': dataProtection};
}
