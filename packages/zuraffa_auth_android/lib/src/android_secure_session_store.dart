import 'dart:convert';

import 'package:zuraffa_session/zuraffa_session.dart';

import 'android_auth_channel.dart';

/// The encrypted session store: `PortableSession` JSON envelopes held in
/// platform-encrypted storage (EncryptedSharedPreferences-shaped) through
/// the injected [AndroidAuthChannel]. Satisfies the `SessionPort`
/// contract — a corrupted payload reads as signed-out, never throws.
class AndroidSecureSessionStore implements SessionPort {
  static const String keyPrefix = 'auth-session:';

  final AndroidAuthChannel channel;

  const AndroidSecureSessionStore({required this.channel});

  @override
  Future<void> save(PortableSession session) async {
    await channel.call('secureWrite', {
      'key': '$keyPrefix${session.id}',
      'value': jsonEncode(session.toJson()),
    });
  }

  @override
  Future<PortableSession?> load(String id) async {
    final payload = await channel.call('secureRead', {'key': '$keyPrefix$id'});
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
    final payload = await channel.call('secureKeys', {'prefix': keyPrefix});
    final keys = (payload?['keys'] as List?) ?? const [];
    final sessions = <PortableSession>[];
    for (final key in keys) {
      final name = key as String;
      if (!name.startsWith(keyPrefix)) continue;
      final session = await load(name.substring(keyPrefix.length));
      if (session != null) sessions.add(session);
    }
    return sessions;
  }

  @override
  Future<bool> delete(String id) async {
    final payload = await channel.call('secureDelete', {'key': '$keyPrefix$id'});
    return payload?['deleted'] == true;
  }
}
