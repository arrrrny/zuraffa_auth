import 'package:test/test.dart';

import 'package:zuraffa_auth/zuraffa_auth.dart';

void main() {
  test('the session surface re-exports the v8 session types', () {
    final store = InMemorySessionStore();
    expect(store, isA<SessionStorePort>());
    expect(SessionFailures.notFoundCode, 'session.not_found');
    expect(SessionMeta, isNotNull);
    expect(SessionSnapshot, isNotNull);
    expect(SessionService, isNotNull);
    expect(CookieRecord, isNotNull);
    expect(StoragePartition, isNotNull);
    expect(StorageRecord, isNotNull);
  });
}
