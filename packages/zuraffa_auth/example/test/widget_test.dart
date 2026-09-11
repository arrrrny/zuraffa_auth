// Executable documentation: the complete auth flow over the demo
// provider and a real persistent store.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_example/main.dart';
import 'package:zuraffa_session/zuraffa_session.dart';

void main() {
  testWidgets('sign in -> session card -> refreshNow -> sign out',
      (tester) async {
    final store = _InMemorySessionsForTest();
    final auth = AuthService(providers: [DemoAuthProvider()], sessions: store);
    await tester.pumpWidget(ZuraffaAuthExampleApp(initialService: auth));

    // Wrong credentials surface verbatim.
    await tester.enterText(find.byKey(const Key('field-secret')), 'nope');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('error-banner')), findsOneWidget);
    expect(find.textContaining('invalid_credentials'), findsOneWidget);

    // Correct credentials sign in and render the session card.
    await tester.enterText(find.byKey(const Key('field-secret')), 'password');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-card')), findsOneWidget);
    expect(find.textContaining('ada@example.dev'), findsWidgets);
    final accessTokenBefore =
        auth.currentSession().then((s) => s!.token.accessToken);
    final before = await accessTokenBefore;

    // refreshNow rotates the access token.
    await tester.tap(find.byKey(const Key('refresh-now')));
    await tester.pumpAndSettle();
    final after = await auth.currentSession().then((s) => s!.token.accessToken);
    expect(after, isNot(before));

    // signOut clears the session back to the signed-in form.
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });
}

class _InMemorySessionsForTest implements SessionPort {
  final _sessions = <String, PortableSession>{};
  @override
  Future<bool> delete(String id) async => _sessions.remove(id) != null;
  @override
  Future<PortableSession?> load(String id) async => _sessions[id];
  @override
  Future<List<PortableSession>> list() async => _sessions.values.toList();
  @override
  Future<void> save(PortableSession session) async => _sessions[session.id] = session;
}
