# zuraffa_auth example

A working offline auth demo on **android, ios and macos** plus a headless
verification suite exercising **all 6 packages** in the `zuraffa_auth`
federated plugin family (`REQ-01..REQ-11` from `EXAMPLE_PLAN.md`).

## Workspace & Path Setup

This example lives at `packages/zuraffa_auth/example` (the pub.dev-discovered
location for `zuraffa_auth`) and participates in the root Dart pub workspace
(`resolution: workspace`). All sibling packages are wired explicitly by
relative `path:` dependencies in `pubspec.yaml`:

- `zuraffa_auth` (`path: ../`)
- `zuraffa_auth_platform_interface` (`path: ../../zuraffa_auth_platform_interface`)
- `zuraffa_auth_android` (`path: ../../zuraffa_auth_android`)
- `zuraffa_auth_ios` (`path: ../../zuraffa_auth_ios`)
- `zuraffa_auth_macos` (`path: ../../zuraffa_auth_macos`)
- `zuraffa_auth_firebase` (`path: ../../zuraffa_auth_firebase`)

## Run & Verify

```bash
# From packages/zuraffa_auth/example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2

# Interactive app
flutter run
```

## Public Surface & Requirements Matrix

| ID | Package / Barrel | Public Surface | Assertions |
| -- | ---------------- | -------------- | ---------- |
| REQ-01 | `zuraffa_auth` / `zuraffa_auth.dart` | `AuthIdentity`, `AuthSession`, `AuthToken`, `AuthProviderKind`, `AuthCredentials`, `AuthResult` + Zorphy companions | `toWire`/`fromWire` round-trip, null-clearing `copyWith`, `Fields`, `Lenses`, `MockData`, `AuthSessionPatch`, `AuthSessionWireFixtures` |
| REQ-02 | `zuraffa_auth` / `zuraffa_auth.dart` | `AuthProvider`, `AuthFailures`, `AuthService` | `signIn`, `restore`, `currentSession`, `refreshNow`, `signOut`, typed `AppFailure` codes (`invalid_credentials`, `unknown_provider`, `not_signed_in`, `refresh_failed`) |
| REQ-03 | `zuraffa_auth` / `zuraffa_auth.dart` | `AuthModule`, `zuraffa_session` compat re-exports | `start`/`stop` idempotence, constructor-injected store/providers, injected registry disposal, compat re-exports |
| REQ-04 | `zuraffa_auth` / `zuraffa_auth.dart` | `CredentialStreamProvider`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod`, `FirebaseAuthGateway` | Anonymous/Google/Apple sign-in, exception-to-`AppFailure`, credential stream emission & malformed event handling |
| REQ-05 | `zuraffa_auth_platform_interface` | `AuthPlatformPort`, `UnimplementedAuthPlatform`, `AuthPlatformVerifyToken`, `authPlatform` | Default `platform_unimplemented`, `verifyToken` valid/invalid/malformed, register & `resetForTesting` |
| REQ-06 | `zuraffa_auth_platform_interface` | `ChannelInvoke`, `ChannelListen`, `PlatformErrorMapper`, `PlatformAuthEnvelope` | Envelope decode, malformed/thrown/timeout failures, custom error mapping, event stream |
| REQ-07 | `zuraffa_auth_android` | `AndroidAuthChannel`, `AndroidAuthContext`, `AndroidAuthException`, `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidSecureCredentialProvider` | Sign-in, session & credential CRUD, `AndroidAuthException` mapping via fake `ChannelInvoke` |
| REQ-08 | `zuraffa_auth_ios` | `IosAuthChannel`, `IosAuthContext`, `IosAuthException`, `IosCredentialAuthProvider`, `IosKeychainPolicy`, `IosKeychainSessionStore`, `IosSecureCredentialProvider` | Keychain policy propagation & `invalid_policy`, null read, credential CRUD, `IosAuthException` mapping |
| REQ-09 | `zuraffa_auth_macos` | `MacosAuthChannel`, `MacosAuthContext`, `MacosAuthException`, `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosSecureCredentialProvider` | Partition-scoped writes, `dataProtection`, credential CRUD, `MacosAuthException` mapping |
| REQ-10 | `zuraffa_auth_firebase` | `FirebaseAuthChannel`, `FirebasePluginsGateway` (+ 5 re-exports) | Re-export identity parity with `zuraffa_auth`, offline `protocolCode`, channel call/events |
| REQ-11 | All 6 `example/` dirs | `ZuraffaAuthExampleApp`, `DemoAuthProvider`, `AuthPage`, pub.dev example metadata | Valid `publish_to: none` + `path: ../` across all 6 packages, accurate API docs, widget + headless verification tests |

## Known Gaps & Workarounds

- **[arrrrny/zuraffa_auth#65](https://github.com/arrrrny/zuraffa_auth/issues/65)** —
  `zuraffa_auth` endorses `default_package: zuraffa_auth_android/ios/macos`,
  but those siblings are pure-Dart packages without
  `flutter.plugin.implements: zuraffa_auth`, causing repeated Flutter plugin
  warnings during `pub get`/`analyze`/`test`. Examples wire siblings directly
  via relative `path:` dependencies. Tracked in
  `.workarounds/federated-plugin-endorsement/workaround.md`.
