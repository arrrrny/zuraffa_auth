# zuraffa_auth — monorepo

Typed authentication for the
[Zuraffa](https://pub.dev/packages/zuraffa) ecosystem: pluggable
providers behind a pure-Dart port, token auto-refresh, and session
persistence via zuraffa_session.

## Packages

| Package | Description |
| --- | --- |
| [`packages/zuraffa_auth`](packages/zuraffa_auth/) | App-facing package: `AuthService`, `AuthProvider` port, session restore + auto-refresh, the Firebase provider's pure-Dart core |
| [`packages/zuraffa_auth_platform_interface`](packages/zuraffa_auth_platform_interface/) | Shared channel-envelope core for the adapters: decode, typed-error plumbing, timeout policy |
| [`packages/zuraffa_auth_android`](packages/zuraffa_auth_android/) | Android adapter (Credential-Manager-shaped provider + encrypted session store) |
| [`packages/zuraffa_auth_ios`](packages/zuraffa_auth_ios/) | iOS adapter (Apple-authorization provider + Keychain store) |
| [`packages/zuraffa_auth_macos`](packages/zuraffa_auth_macos/) | macOS adapter (local-authorization provider + partition-scoped Keychain store) |
| [`packages/zuraffa_auth_firebase`](packages/zuraffa_auth_firebase/) | Firebase adapter (anonymous/Google/Apple on the port + the credential stream token exchanges consume) |

## Platform support

| Package | Android | iOS | macOS | Pure Dart host |
| --- | --- | --- | --- | --- |
| `zuraffa_auth` | ✅ via adapter | ✅ via adapter | ✅ via adapter | ✅ |
| `zuraffa_auth_platform_interface` | ✅ | ✅ | ✅ | ✅ |
| `zuraffa_auth_android` | ✅ | — | — | — |
| `zuraffa_auth_ios` | — | ✅ | — | — |
| `zuraffa_auth_macos` | — | — | ✅ | — |
| `zuraffa_auth_firebase` | ✅ | ✅ | ✅ | — |

`zuraffa_auth` and `zuraffa_auth_platform_interface` are pure Dart and run anywhere
Dart does; the adapters inject the platform channel, so shipping auth on a
platform means adding that platform's adapter next to the app-facing
package. `zuraffa_auth_firebase` is a Flutter package — its sign-in core is
pure Dart, but it carries the plugin plumbing and runs where Firebase does.

## Install (fleet 8.0.0-dev.59)

The zuraffa family ships mono-version: every member carries the same
version number and in-family constraints move together on each fleet bump
([PUBLISH.md](PUBLISH.md)). Releases ship only through the mono bump —
never publish a member on its own.

```yaml
dependencies:
  zuraffa_auth: ^8.0.0-dev.59
  # add the adapter(s) for the platforms you ship:
  zuraffa_auth_android: ^8.0.0-dev.59
  zuraffa_auth_ios: ^8.0.0-dev.59
  zuraffa_auth_macos: ^8.0.0-dev.59
  # or the Firebase adapter — it pulls firebase_auth/google_sign_in/
  # sign_in_with_apple so the app never imports them directly:
  zuraffa_auth_firebase: ^8.0.0-dev.59
```

The Firebase adapter's real-project setup (Firebase project, Google/Apple
plumbing, credential-stream wiring) is documented in its
[README](packages/zuraffa_auth_firebase/README.md).

## Developing from a fresh clone

The packages form one Dart pub workspace: the root `pubspec.yaml` lists every
member and each member declares `resolution: workspace`, so the family
resolves itself from this checkout with no committed
`dependency_overrides` (#30, #32):

```bash
dart pub get        # from the repo root: resolves every member at once
# then run one member's slice, e.g.
(cd packages/zuraffa_auth && dart test -j 2)
```

The Flutter SDK is required for the one Flutter member
(`zuraffa_auth_firebase`) and the example app; `flutter pub get` at the root
covers them. `scripts/strip_fleet_overrides.sh` is kept as a no-op guard for
the fleet tooling that can re-add out-of-repo sibling stanzas
([PUBLISH.md](PUBLISH.md), [#22](https://github.com/arrrrny/zuraffa_auth/issues/22)).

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
