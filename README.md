# zuraffa_auth

Typed authentication for the Zuraffa ecosystem — pluggable providers behind a pure-Dart port, with token auto-refresh and session persistence via zikzak_session.

## Usage

```dart
final auth = AuthService(
  providers: [MyPasswordProvider()],   // any AuthProvider adapter
  sessions: FileSessionStore(storeDir), // persistence via zikzak_session
);

final session = await auth.signIn(kimi,
    AuthCredentials(identifier: ada, secret: pw));

// after an app restart:
final restored = await auth.restore();

// current session — auto-refreshes an expired token:
final current = await auth.currentSession();
