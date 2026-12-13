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
  Future<void> save(SessionSnapshot snapshot, {required ZfaContext ctx}) async {
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toSecureJson()),
      ..._flavorArgs,
      'partitions': [context.bundleId],
    });
    if (result.isErr) throw result.errorOrNull!;
  }

  @override
  Future<SessionSnapshot?> load(String id, {required ZfaContext ctx}) async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$id',
      ..._flavorArgs,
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
      ..._flavorArgs,
    });
    if (result.isErr) throw result.errorOrNull!;
    return result.valueOrNull?['deleted'] == true;
  }

  /// FR-008: the declared keychain flavor travels on every call.
  Map<String, Object?> get _flavorArgs => {'dataProtection': dataProtection};
}
