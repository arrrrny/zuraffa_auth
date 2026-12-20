// Executable documentation: the complete auth flow over the demo
// provider and a real persistent store.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_example/main.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void main() {
  testWidgets('sign in -> session card -> refreshNow -> sign out', (
    tester,
  ) async {
    final store = InMemorySessionStore();
    final auth = AuthService(providers: [DemoAuthProvider()], sessions: store);
    final ctx = ZfaContext.root();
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
    final before = (await auth.currentSession(context: ctx))
        .valueOrNull!
        .token
        .accessToken;

    // refreshNow rotates the access token.
    await tester.tap(find.byKey(const Key('refresh-now')));
    await tester.pumpAndSettle();
    final after = (await auth.currentSession(context: ctx))
        .valueOrNull!
        .token
        .accessToken;
    expect(after, isNot(before));

    // signOut clears the session back to the signed-in form.
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });
}
