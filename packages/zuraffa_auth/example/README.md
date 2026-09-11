# zuraffa_auth example

A fully working auth demo on **android, ios and macos**: sign in, inspect
the persisted session, refresh tokens, sign out — and watch the session
**survive an app restart** through the real `FileSessionStore`.

| Plugin operation | Where in the app |
| --- | --- |
| `signIn(providerId, credentials)` | the sign-in card (provider `demo`; secret `password` signs in, anything else exercises `invalid_credentials`) |
| `restore()` | the restore row + automatic on app start (the session persists via `FileSessionStore`) |
| `currentSession()` / token expiry | the session card (identity, provider, access token, expiry) |
| `refreshNow()` | the refreshNow button — the access token rotates visibly |
| `signOut()` | the sign-out button (revokes best-effort + clears the persisted session) |
| `AuthException` | surfaced verbatim in the error banner (`invalid_credentials`, `unknown_provider`, `not_signed_in`, `refresh_failed`) |

The `demo` provider is the example's simulator (the template's
in-memory seam). The federated packages (`zuraffa_auth_android` /
`_ios` / `_macos`) register the real platform credential providers and
secure stores — wire them with their `register*AuthDependencies` calls
in place of the demo provider for live sign-in.

## Run

```sh
flutter pub get
flutter run            # pick an android / ios / macos device
```

The widget test drives the complete flow (sign in → card → refresh →
sign out + the error path) as executable documentation.

This example follows the general zuraffa plugin-example contract —
`~/Developer/zuraffa/templates/plugin-example/TEMPLATE.md` (scaffold,
real-driver-first composition root, simulator switch, one panel per
operation, verbatim error banner, full-flow widget test, verification
checklist).
