# zuraffa_auth — monorepo

Typed authentication for the
[Zuraffa](https://pub.dev/packages/zuraffa) ecosystem: pluggable
providers behind a pure-Dart port, token auto-refresh, and session
persistence via zuraffa_session.

## Packages

| Package | Description |
| --- | --- |
| [`packages/zuraffa_auth`](packages/zuraffa_auth/) | App-facing package: `AuthService`, `AuthProvider` port, session restore + auto-refresh |
| [`packages/zuraffa_auth_platform`](packages/zuraffa_auth_platform/) | Shared channel-envelope core for the adapters: decode, typed-error plumbing, timeout policy |
| [`packages/zuraffa_auth_android`](packages/zuraffa_auth_android/) | Android adapter (Credential-Manager-shaped provider + encrypted session store) |
| [`packages/zuraffa_auth_ios`](packages/zuraffa_auth_ios/) | iOS adapter (Apple-authorization provider + Keychain store) |
| [`packages/zuraffa_auth_macos`](packages/zuraffa_auth_macos/) | macOS adapter (local-authorization provider + partition-scoped Keychain store) |

## Platform support

| Package | Android | iOS | macOS | Pure Dart host |
| --- | --- | --- | --- | --- |
| `zuraffa_auth` | ✅ via adapter | ✅ via adapter | ✅ via adapter | ✅ |
| `zuraffa_auth_platform` | ✅ | ✅ | ✅ | ✅ |
| `zuraffa_auth_android` | ✅ | — | — | — |
| `zuraffa_auth_ios` | — | ✅ | — | — |
| `zuraffa_auth_macos` | — | — | ✅ | — |

`zuraffa_auth` and `zuraffa_auth_platform` are pure Dart and run anywhere
Dart does; the adapters inject the platform channel, so shipping auth on a
platform means adding that platform's adapter next to the app-facing
package.

## Install (fleet 7.3.0)

The zuraffa family ships mono-version: every member carries the same
version number and in-family constraints move together on each fleet bump
([PUBLISH.md](PUBLISH.md)). Releases ship only through the mono bump —
never publish a member on its own.

```yaml
dependencies:
  zuraffa_auth: ^7.3.0
  # add the adapter(s) for the platforms you ship:
  zuraffa_auth_android: ^7.3.0
  zuraffa_auth_ios: ^7.3.0
  zuraffa_auth_macos: ^7.3.0
```

## Adoption status

Healthy but unconsumed: the package builds, tests, and publishes as a
first-class fleet member (CI runs analyze, test, and a publish dry-run for
every member), but no app consumes its API today — zik_zak removed its
declared-but-never-imported pubspec entry on 2026-10-11. Re-adoption into
zik_zak is justified when the app ships an auth surface that maps to
`AuthService`/`AuthProvider` — sign-in, token auto-refresh, or
adapter-backed stores (Credential Manager, Keychain) — and takes the
family at the current mono version.

Publish from each package directory (`packages/<name>`); the federated
siblings depend on each other via hosted dependencies.

See [`specs/`](specs/) for the spec-driven development records.
