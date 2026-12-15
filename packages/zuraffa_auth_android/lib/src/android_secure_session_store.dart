import 'dart:convert';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'android_auth_channel.dart';

/// The encrypted session store: `SessionSnapshot` JSON envelopes held in
/// platform-encrypted storage (EncryptedSharedPreferences-shaped) through
/// the injected [AndroidAuthChannel]. Satisfies the zuraffa_session v8
/// [SessionStorePort] contract — an unreadable payload reads as signed-out,
/// while a channel/storage error is surfaced (never silently "signed out").
class AndroidSecureSessionStore implements SessionStorePort {
  static const String keyPrefix = 'auth-session:';

  final AndroidAuthChannel channel;

  const AndroidSecureSessionStore({required this.channel});

  @override
  Future<void> save(SessionSnapshot snapshot, {required ZfaContext ctx}) async {
    final result = await channel.call('secureWrite', {
      'key': '$keyPrefix${snapshot.metadata.id}',
      'value': jsonEncode(snapshot.toSecureJson()),
    });
    if (result.isErr) throw result.errorOrNull!;
  }

  @override
  Future<SessionSnapshot?> load(String id, {required ZfaContext ctx}) async {
    final result = await channel.call('secureRead', {'key': '$keyPrefix$id'});
    // A transport/storage denial is not "signed out": surface it instead of
    // letting the caller mistake it for an absent session.
    if (result.isErr) throw result.errorOrNull!;
    final value = result.valueOrNull?['value'];
    if (value is! String) return null;
    try {
      return SessionSnapshot.fromSecureJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
    } on Object {
      // An unreadable persisted session reports as not-found, never crashes.
      return null;
    }
  }

  @override
  Future<List<SessionSnapshot>> listAll({required ZfaContext ctx}) async {
    final result = await channel.call('secureKeys', {'prefix': keyPrefix});
    if (result.isErr) throw result.errorOrNull!;
    final keys = (result.valueOrNull?['keys'] as List?) ?? const [];
    final sessions = <SessionSnapshot>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(keyPrefix)) continue;
      final session = await load(name.substring(keyPrefix.length), ctx: ctx);
      if (session != null) sessions.add(session);
    }
    return sessions;
  }

  @override
  Future<bool> delete(String id, {required ZfaContext ctx}) async {
    final result = await channel.call('secureDelete', {
      'key': '$keyPrefix$id',
    });
    if (result.isErr) throw result.errorOrNull!;
    return result.valueOrNull?['deleted'] == true;
  }
}
