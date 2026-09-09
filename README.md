# zuraffa_auth — monorepo

Typed authentication for the
[Zuraffa](https://pub.dev/packages/zuraffa) ecosystem: pluggable
providers behind a pure-Dart port, token auto-refresh, and session
persistence via zuraffa_session.

## Packages

| Package | Description |
| --- | --- |
| [`packages/zuraffa_auth`](packages/zuraffa_auth/) | App-facing package: `AuthService`, `AuthProvider` port, session restore + auto-refresh |
| [`packages/zuraffa_auth_android`](packages/zuraffa_auth_android/) | Android adapter (Credential-Manager-shaped provider + encrypted session store) |
| [`packages/zuraffa_auth_ios`](packages/zuraffa_auth_ios/) | iOS adapter (Apple-authorization provider + Keychain store) |
| [`packages/zuraffa_auth_macos`](packages/zuraffa_auth_macos/) | macOS adapter (local-authorization provider + partition-scoped Keychain store) |

Publish from each package directory (`packages/<name>`); the federated
siblings depend on each other via hosted dependencies.

See [`specs/`](specs/) for the spec-driven development records.
