---
schema_version: 1
repo: arrrrny/zuraffa_auth
layout: federated-plugin
primary_package: zuraffa_auth@8.0.0-dev.66
generated_from_commit: 2c30e5c
existing_example_status: partial
packages:
  - name: zuraffa_auth
    path: packages/zuraffa_auth
    kind: flutter
    example_dir: packages/zuraffa_auth/example
    entrypoint: packages/zuraffa_auth/example/lib/main.dart
  - name: zuraffa_auth_platform_interface
    path: packages/zuraffa_auth_platform_interface
    kind: dart
    example_dir: packages/zuraffa_auth_platform_interface/example
    entrypoint: packages/zuraffa_auth_platform_interface/example/bin/zuraffa_auth_platform_interface_example.dart
  - name: zuraffa_auth_android
    path: packages/zuraffa_auth_android
    kind: dart
    example_dir: packages/zuraffa_auth_android/example
    entrypoint: packages/zuraffa_auth_android/example/bin/zuraffa_auth_android_example.dart
  - name: zuraffa_auth_ios
    path: packages/zuraffa_auth_ios
    kind: dart
    example_dir: packages/zuraffa_auth_ios/example
    entrypoint: packages/zuraffa_auth_ios/example/bin/zuraffa_auth_ios_example.dart
  - name: zuraffa_auth_macos
    path: packages/zuraffa_auth_macos
    kind: dart
    example_dir: packages/zuraffa_auth_macos/example
    entrypoint: packages/zuraffa_auth_macos/example/bin/zuraffa_auth_macos_example.dart
  - name: zuraffa_auth_firebase
    path: packages/zuraffa_auth_firebase
    kind: flutter
    example_dir: packages/zuraffa_auth_firebase/example
    entrypoint: packages/zuraffa_auth_firebase/example/lib/main.dart
total_requirements: 11
---

# Example Plan — zuraffa_auth

## 1. Package Mission, Ecosystem Role & Repo Rules

- **Mission**: Typed authentication for the Zuraffa ecosystem providing pluggable `AuthProvider` adapters, token auto-refresh, encrypted session persistence via `zuraffa_session`, a shared platform-channel envelope interface, and federated adapters for Android, iOS, macOS, and Firebase.
- **Ecosystem role**: Federated plugin family built on `zuraffa_core` (v8 kernel), `zuraffa_session`, `zorphy`, and `zorphy_annotation`. Ships mono-versioned at `8.0.0-dev.66` with one Dart pub workspace (`resolution: workspace` across all 6 publishable packages and the app-facing example).
- **Package & barrel inventory**:
  - `zuraffa_auth` (`packages/zuraffa_auth`) — barrel `zuraffa_auth.dart` (29 symbols: 15 primary, 14 companions across 3 Zorphy parents; re-exports 1 symbol from `package:zuraffa_session/zuraffa_session.dart`).
  - `zuraffa_auth_platform_interface` (`packages/zuraffa_auth_platform_interface`) — barrel `zuraffa_auth_platform_interface.dart` (8 primary symbols).
  - `zuraffa_auth_android` (`packages/zuraffa_auth_android`) — barrel `zuraffa_auth_android.dart` (6 primary symbols).
  - `zuraffa_auth_ios` (`packages/zuraffa_auth_ios`) — barrel `zuraffa_auth_ios.dart` (7 primary symbols).
  - `zuraffa_auth_macos` (`packages/zuraffa_auth_macos`) — barrel `zuraffa_auth_macos.dart` (6 primary symbols).
  - `zuraffa_auth_firebase` (`packages/zuraffa_auth_firebase`) — barrel `zuraffa_auth_firebase.dart` (2 primary symbols; re-exports `CredentialStreamProvider`, `FirebaseAuthGateway`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod` from `zuraffa_auth`).
  - No CLI executables (`bin/` is empty across all packages).
- **Mandatory repo rules** (from `AGENTS.md` and `~/.agents/AGENTS.md`):
  - Zorphy/zfa CLI generation rule: never hand-write `$Entity` specs or hand-edit `*.zorphy.dart` parts (`auth_identity.zorphy.dart`, `auth_session.zorphy.dart`, `auth_token.zorphy.dart`); always regenerate with `zorphy` / `build_runner`.
  - Misfire rule: stop immediately on any failure, file an issue (`arrrrny/zuraffa` for framework misfires, `arrrrny/zuraffa_auth` for repo misfires), apply a minimal documented workaround linking the issue, and continue.
  - Typed `AppFailure` boundaries only; never leak raw exceptions across ports.
  - Test concurrency cap: `flutter test --concurrency=2` and `dart test -j 2`.
  - Local CI: run `./scripts/local_ci.sh` (GitHub Actions is billing-blocked on private repos).
  - Spelling rule: GitHub owner is `arrrrny` (exactly four `r`s).

## 2. Current Example Audit & Pub.dev Compliance Gap

The app-facing package has a working 454-line Flutter example (`lib/main.dart` + `test/widget_test.dart`), while the workspace root and all 5 sibling packages contain only `README.md` stubs with zero Dart files and no `pubspec.yaml`.

| Check | Current State | Required Target | Gap? |
| ----- | ------------- | --------------- | ---- |
| Example directory location | `packages/zuraffa_auth/example/` exists (real Flutter app); root `example/` and 5 sibling `example/` dirs contain only `README.md` | Pub.dev-discoverable runnable `example/` inside each publishable package | Yes |
| `example/pubspec.yaml` | Present in `packages/zuraffa_auth/example/` (`publish_to: 'none'`, `resolution: workspace`, `path: ../` for `zuraffa_auth` and `path: ../../zuraffa_auth_platform_interface`); missing in all 5 siblings | `publish_to: none` + local `path:` dependency in every publishable package example | Yes |
| `example/README.md` | Present in all dirs, but `packages/zuraffa_auth/example/README.md` cites `AuthException` (not exported by `zuraffa_auth.dart`, which exports `AuthFailures` and `FirebaseAuthException`) and omits `AuthModule`, `AuthIdentity`, `CredentialStreamProvider`, and federated adapters | Full feature x surface x assertion table + accurate API names + run commands | Yes |
| Entrypoint (`lib/main.dart` or `bin/<pkg>_example.dart`) | `packages/zuraffa_auth/example/lib/main.dart` (402 lines) + `test/widget_test.dart` (52 lines); 0 Dart lines in all 5 siblings | Self-verifying runnable demo exiting non-zero on failure for every package | Yes |
| Headless verification test (Flutter/plugins) | `packages/zuraffa_auth/example/test/widget_test.dart` covers 8/15 primary symbols; missing `example/test/example_verification_test.dart` covering all 15 + Firebase | `example/test/example_verification_test.dart` passing under `flutter test --concurrency=2` | Yes |
| Primary API coverage | 8 / 44 primary symbols covered across all 6 packages (8 / 15 in `zuraffa_auth`, 0 / 29 across siblings) | 100% of primary runtime, provider, module, platform-interface, and adapter symbols | Yes |

### Federated Sibling Coverage Status

| Publishable Package | Path | `example_dir` | Current Files | Covered / Primary | Verification Mode |
| ------------------- | ---- | ------------- | ------------- | ----------------- | ----------------- |
| `zuraffa_auth` | `packages/zuraffa_auth` | `packages/zuraffa_auth/example` | `pubspec.yaml`, `README.md`, `lib/main.dart`, `test/widget_test.dart` | 8 / 15 | Flutter widget + headless verification test |
| `zuraffa_auth_platform_interface` | `packages/zuraffa_auth_platform_interface` | `packages/zuraffa_auth_platform_interface/example` | `README.md` only | 0 / 8 | Pure-Dart `dart run` with fake `ChannelInvoke` / `ChannelListen` |
| `zuraffa_auth_android` | `packages/zuraffa_auth_android` | `packages/zuraffa_auth_android/example` | `README.md` only | 0 / 6 | Pure-Dart `dart run` with fake `ChannelInvoke` |
| `zuraffa_auth_ios` | `packages/zuraffa_auth_ios` | `packages/zuraffa_auth_ios/example` | `README.md` only | 0 / 7 | Pure-Dart `dart run` with fake `ChannelInvoke` |
| `zuraffa_auth_macos` | `packages/zuraffa_auth_macos` | `packages/zuraffa_auth_macos/example` | `README.md` only | 0 / 6 | Pure-Dart `dart run` with fake `ChannelInvoke` |
| `zuraffa_auth_firebase` | `packages/zuraffa_auth_firebase` | `packages/zuraffa_auth_firebase/example` | `README.md` only | 0 / 2 (+5 re-exported) | `flutter test --concurrency=2` with fake `TestDefaultBinaryMessengerBinding` / gateway |

### Already Covered vs Missing in `packages/zuraffa_auth/example`

- **Already covered** (8 primary symbols): `AuthCredentials`, `AuthResult`, `AuthProvider`, `AuthFailures`, `AuthSession`, `AuthToken`, `AuthProviderKind`, `AuthService` (exercising `signIn`, `restore`, `currentSession`, `refreshNow`, `signOut`, and `FileSessionStore`-style JSON persistence).
- **Missing** (7 primary symbols in `zuraffa_auth`): `AuthIdentity`, `CredentialStreamProvider`, `AuthModule`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod`, `FirebaseAuthGateway`.
- **Missing** (all 29 primary symbols across siblings): complete offline coverage for `_platform_interface`, `_android`, `_ios`, `_macos`, and `_firebase`.
- **Compliance note**: `packages/zuraffa_auth/example/pubspec.yaml` declares `resolution: workspace` alongside `path:` entries for `zuraffa_auth` and `zuraffa_auth_platform_interface` (plus hosted `zuraffa_core: ^8.0.0-dev.66`). Also note the misleading comment claiming "the example is outside the workspace" even though `resolution: workspace` is set at line 5.

## 3. Execution & Verification Harness

```bash
# 1. Resolve workspace dependencies from repo root
flutter pub get

# 2. Code generation (only needed if modifying Zorphy archetypes in packages/zuraffa_auth)
# (cd packages/zuraffa_auth && dart run build_runner build --delete-conflicting-outputs)

# 3. Format & strict analysis
cd packages/zuraffa_auth/example
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos

# 4. Run app-facing headless verification test
flutter test --concurrency=2 test/example_verification_test.dart

# 5. Run pure-Dart sibling examples offline
cd ../../zuraffa_auth_platform_interface/example && dart pub get && dart run
cd ../../zuraffa_auth_android/example && dart pub get && dart run
cd ../../zuraffa_auth_ios/example && dart pub get && dart run
cd ../../zuraffa_auth_macos/example && dart pub get && dart run

# 6. Run Firebase Flutter adapter example test offline
cd ../../zuraffa_auth_firebase/example && flutter pub get && flutter test --concurrency=2 test/example_verification_test.dart
```

- **Exit-code & output contract**: Prints `[PASS] REQ-XX: <title>` for each requirement, `[WORKAROUND arrrrny/zuraffa_auth#N]` or `[BLOCKED arrrrny/zuraffa_auth#N]` if an issue was filed, and ends with `ALL CHECKS PASSED` (exit 0). Any unexpected assertion failure exits non-zero.
- **Offline determinism strategy**: Use an in-memory/demo `AuthProvider` and temp-directory `SessionStorePort` for `zuraffa_auth`; inject fake `ChannelInvoke` and `ChannelListen` callbacks for `_platform_interface`, `_android`, `_ios`, and `_macos`; use a fake `FirebaseAuthGateway` and `TestDefaultBinaryMessengerBinding` mock handlers for `_firebase` so zero live credentials, Firebase projects, Keychain prompts, or network calls occur.

## 4. Exhaustive Requirements Matrix

| ID | Package / Barrel | Feature Area | Public Surface | Core Assertions | Status |
| -- | ---------------- | ------------ | -------------- | --------------- | ------ |
| REQ-01 | `zuraffa_auth` / `zuraffa_auth.dart` | Domain Entities & Zorphy Archetypes | `AuthIdentity`, `AuthSession`, `AuthToken`, `AuthProviderKind`, `AuthCredentials`, `AuthResult` | Wire round-trip, null-clearing `copyWith`, equality, mock data, enum values | PASS |
| REQ-02 | `zuraffa_auth` / `zuraffa_auth.dart` | Core Auth Service & Failures | `AuthProvider`, `AuthFailures`, `AuthService` | `signIn`, `restore`, `currentSession`, `refreshNow`, `signOut`, typed failures | PASS |
| REQ-03 | `zuraffa_auth` / `zuraffa_auth.dart` | Module Composition & Session Re-export | `AuthModule`, `zuraffa_session` re-export | Module `start`/`stop`, constructor-injected store/providers, session persistence | PASS |
| REQ-04 | `zuraffa_auth` / `zuraffa_auth.dart` | Core Firebase Provider Contract | `CredentialStreamProvider`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod`, `FirebaseAuthGateway` | Anonymous/Google/Apple sign-in, credential stream emission, exception-to-`AppFailure` | PASS |
| REQ-05 | `zuraffa_auth_platform_interface` / `zuraffa_auth_platform_interface.dart` | Platform Port & Token Verification | `AuthPlatformPort`, `UnimplementedAuthPlatform`, `AuthPlatformVerifyToken`, `authPlatform` | Default returns unimplemented failure; `verifyToken` extension handles valid/invalid/malformed payloads | PASS |
| REQ-06 | `zuraffa_auth_platform_interface` / `zuraffa_auth_platform_interface.dart` | Channel Envelope & Error Mapping | `ChannelInvoke`, `ChannelListen`, `PlatformErrorMapper`, `PlatformAuthEnvelope` | Envelope encode/decode, timeout policy, error mapping to `AppFailure` | PASS |
| REQ-07 | `zuraffa_auth_android` / `zuraffa_auth_android.dart` | Android Adapter Offline | `AndroidAuthChannel`, `AndroidAuthContext`, `AndroidAuthException`, `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidSecureCredentialProvider` | Sign-in, secure session CRUD, channel error translation via fake `ChannelInvoke` | PASS |
| REQ-08 | `zuraffa_auth_ios` / `zuraffa_auth_ios.dart` | iOS Adapter & Keychain Policy Offline | `IosAuthChannel`, `IosAuthContext`, `IosAuthException`, `IosCredentialAuthProvider`, `IosKeychainPolicy`, `IosKeychainSessionStore`, `IosSecureCredentialProvider` | Policy propagation on Keychain writes, sign-in/out, error mapping via fake `ChannelInvoke` | PASS |
| REQ-09 | `zuraffa_auth_macos` / `zuraffa_auth_macos.dart` | macOS Adapter & Partition Keychain Offline | `MacosAuthChannel`, `MacosAuthContext`, `MacosAuthException`, `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosSecureCredentialProvider` | Partition-scoped session writes, sign-in/out, error mapping via fake `ChannelInvoke` | PASS |
| REQ-10 | `zuraffa_auth_firebase` / `zuraffa_auth_firebase.dart` | Firebase Adapter & Re-export Parity | `FirebaseAuthChannel`, `FirebasePluginsGateway` (+ 5 re-exports) | Channel invocation via fake seams, re-export identity with `zuraffa_auth` | PASS |
| REQ-11 | `zuraffa_auth` / `example/` | Pub.dev Hygiene & Headless App Verification | `packages/zuraffa_auth/example` | Updated README, accurate workspace/path docs, full `flutter test --concurrency=2` pass | WORKAROUND(#65) |

### REQ-01: Domain Entities & Zorphy Archetype Contracts

- **Package & Barrel(s)**: `zuraffa_auth` — `package:zuraffa_auth/zuraffa_auth.dart`
- **Target Example File(s)**: `packages/zuraffa_auth/example/test/example_verification_test.dart`
- **Public Surface Covered**: `AuthIdentity`, `AuthSession`, `AuthToken`, `AuthProviderKind`, `AuthCredentials`, `AuthResult` (plus 14 generated Zorphy companions across `AuthIdentity`, `AuthSession`, `AuthToken`: `CopyWith`, `Fields`, `Lenses`, `MockData`, `WireFixtures` where emitted)
- **Scenario to Implement**: Construct `AuthIdentity`, `AuthSession`, and `AuthToken` with both populated and null optional fields (`displayName`, `email`, `refreshToken`, `expiresAt`), serialize with `toWire()`, deserialize with `fromWire()`, apply `copyWith` including clearing nullable fields, construct `AuthCredentials` and `AuthResult`, and iterate every `AuthProviderKind` value.
- **Assertions Required**:
  - `toWire()` / `fromWire()` round-trip preserves equality for `AuthIdentity`, `AuthSession`, and `AuthToken`.
  - `copyWith` clears nullable fields cleanly (does not silently retain previous values).
  - Corrupt wire maps fail as typed boundary errors rather than unhandled exceptions.
  - All `AuthProviderKind.values` are enumerable and distinct.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether generated `copyWith` actually clears nullable fields (`email`, `displayName`, `refreshToken`) to `null`.
  - Confirm `AuthToken.fromWire` rejects non-int `expiresAt` or missing `accessToken` cleanly.
  - Verify `AuthIdentity` is directly usable and exported (currently uncovered by the existing example).

### REQ-02: Core Auth Service, Provider Port & Typed Failures

- **Package & Barrel(s)**: `zuraffa_auth` — `package:zuraffa_auth/zuraffa_auth.dart`
- **Target Example File(s)**: `packages/zuraffa_auth/example/lib/main.dart`, `packages/zuraffa_auth/example/test/example_verification_test.dart`
- **Public Surface Covered**: `AuthProvider`, `AuthFailures`, `AuthService`
- **Scenario to Implement**: Drive a full `AuthService` lifecycle with an in-memory/demo `AuthProvider` and temp-directory session store: reject invalid credentials, reject unknown provider, reject `refreshNow` when signed out, sign in with valid credentials, restore into a fresh `AuthService` instance, rotate tokens via `refreshNow`, trigger refresh failure when refresh token is absent, and sign out.
- **Assertions Required**:
  - Invalid credentials, unknown provider, not signed in, and refresh failed each yield `Err(AppFailure)` matching `AuthFailures` factories.
  - Fresh `AuthService` calling `restore(context)` recovers the persisted `AuthSession`.
  - `refreshNow(context)` visibly rotates `accessToken` and updates `currentSession()`.
  - `signOut(context)` clears the persisted session so a subsequent `restore` returns `null`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify cancelling `ZfaContext.cancellation` produces a typed cancellation failure instead of throwing.
  - Verify existing example README's claim of `AuthException` is inaccurate (public API uses `AuthFailures` returning `AppFailure`).
  - Verify `signOut` clears the stored session even if the provider's remote revocation returns `Err`.

### REQ-03: `AuthModule` Composition & `zuraffa_session` Compatibility

- **Package & Barrel(s)**: `zuraffa_auth` — `package:zuraffa_auth/zuraffa_auth.dart`
- **Target Example File(s)**: `packages/zuraffa_auth/example/test/example_verification_test.dart`
- **Public Surface Covered**: `AuthModule`, external re-export from `package:zuraffa_session/zuraffa_session.dart` (`show(1)` in `src/session/session_compat.dart`)
- **Scenario to Implement**: Instantiate `AuthModule` with constructor-injected provider(s) and session store, execute `start(context)`, obtain the composed `AuthService`, run a sign-in + restore round-trip, and call `stop()`.
- **Assertions Required**:
  - `AuthModule.start(context)` returns `Ok` and exposes a working `AuthService`.
  - The `zuraffa_session` re-export is reachable from `package:zuraffa_auth/zuraffa_auth.dart` without requiring consumers to import `zuraffa_session` directly for the compat symbol.
  - `AuthModule.stop()` completes cleanly without throwing and updates lifecycle state.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `AuthModule` can be started twice or stopped idempotently without leaking state.
  - Confirm `AuthModule` uses constructor injection and requires no global service locator.

### REQ-04: Core Firebase Auth Provider Contract

- **Package & Barrel(s)**: `zuraffa_auth` — `package:zuraffa_auth/zuraffa_auth.dart`
- **Target Example File(s)**: `packages/zuraffa_auth/example/test/example_verification_test.dart`
- **Public Surface Covered**: `CredentialStreamProvider`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod`, `FirebaseAuthGateway`
- **Scenario to Implement**: Implement an offline fake `FirebaseAuthGateway` and wrap it in `FirebaseAuthProvider` for every `FirebaseSignInMethod` value, verify `CredentialStreamProvider` emits updated credentials/tokens, and throw `FirebaseAuthException` from the fake gateway to assert mapping into typed `AppFailure`.
- **Assertions Required**:
  - Every `FirebaseSignInMethod` constant routes to the expected gateway method and returns `Ok(AuthResult)` on success.
  - `FirebaseAuthException` thrown inside the gateway is caught and returned as `Err(AppFailure)` (never leaked raw).
  - `CredentialStreamProvider` emits deterministic credential updates when driven offline and closes cleanly.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether an unknown/unexpected error code in `FirebaseAuthException` maps cleanly without losing the diagnostic code.
  - Verify `FirebaseAuthProvider` handles null email/displayName on anonymous sign-in.

### REQ-05: `zuraffa_auth_platform_interface` Port, Verify Token & Binding

- **Package & Barrel(s)**: `zuraffa_auth_platform_interface` — `package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_platform_interface/example/bin/zuraffa_auth_platform_interface_example.dart`
- **Public Surface Covered**: `AuthPlatformPort`, `UnimplementedAuthPlatform`, `AuthPlatformVerifyToken`, `authPlatform`
- **Scenario to Implement**: Inspect the default `authPlatform` registry / `UnimplementedAuthPlatform` behavior, verify `AuthPlatformVerifyToken` accepts valid subclasses and rejects invalid tokens, register a fake `AuthPlatformPort` implementation, invoke its contract, and reset back to default.
- **Assertions Required**:
  - `UnimplementedAuthPlatform` returns typed unimplemented failures (or throws only where contract explicitly mandates token failure) without crashing unexpectedly.
  - `AuthPlatformVerifyToken` rejects an unauthorized fake token.
  - `authPlatform` registration and reset restore clean default state.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `UnimplementedAuthPlatform` throws `UnimplementedError` vs returning `Err(AppFailure)`.
  - Confirm resetting `authPlatform` prevents cross-test contamination.

### REQ-06: `zuraffa_auth_platform_interface` Channel Envelope & Error Mapping

- **Package & Barrel(s)**: `zuraffa_auth_platform_interface` — `package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_platform_interface/example/bin/zuraffa_auth_platform_interface_example.dart`
- **Public Surface Covered**: `ChannelInvoke`, `ChannelListen`, `PlatformErrorMapper`, `PlatformAuthEnvelope`
- **Scenario to Implement**: Exercise `PlatformAuthEnvelope` with fake `ChannelInvoke` and `ChannelListen` callbacks across success payloads, malformed/non-map payloads, thrown platform errors, and timeout scenarios; verify `PlatformErrorMapper` maps platform error codes consistently.
- **Assertions Required**:
  - Valid channel maps decode to typed results through `PlatformAuthEnvelope`.
  - Malformed payloads and thrown errors convert via `PlatformErrorMapper` into typed `AppFailure`.
  - Timeout policy converts hung `ChannelInvoke` calls into a typed timeout `AppFailure`.
  - `ChannelListen` streams emit decoded events and propagate errors cleanly.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `PlatformAuthEnvelope` catches non-`Exception` errors or lets raw `FormatException`/`TypeError` escape on bad maps.
  - Verify `ChannelInvoke` timeout cleans up pending listeners/timers.

### REQ-07: `zuraffa_auth_android` Adapter Offline Verification

- **Package & Barrel(s)**: `zuraffa_auth_android` — `package:zuraffa_auth_android/zuraffa_auth_android.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_android/example/bin/zuraffa_auth_android_example.dart`
- **Public Surface Covered**: `AndroidAuthChannel`, `AndroidAuthContext`, `AndroidAuthException`, `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidSecureCredentialProvider`
- **Scenario to Implement**: Inject a fake `ChannelInvoke` into `AndroidAuthChannel`, construct `AndroidAuthContext`, run `AndroidCredentialAuthProvider` and `AndroidSecureCredentialProvider` sign-in/refresh/sign-out flows, persist/read/delete a session through `AndroidSecureSessionStore`, and inject `AndroidAuthException` / platform errors to verify typed failure mapping.
- **Assertions Required**:
  - Expected Android method names and argument maps are sent through the fake `ChannelInvoke`.
  - `AndroidSecureSessionStore` save/load/clear round-trips session data offline.
  - `AndroidAuthException` maps cleanly to `AppFailure` without escaping as an unhandled exception.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether missing/null fields in the Android channel response trigger a typed decode failure rather than a `TypeError`.
  - Verify `AndroidSecureCredentialProvider` and `AndroidCredentialAuthProvider` share consistent provider IDs and error codes.

### REQ-08: `zuraffa_auth_ios` Adapter & Keychain Policy Offline Verification

- **Package & Barrel(s)**: `zuraffa_auth_ios` — `package:zuraffa_auth_ios/zuraffa_auth_ios.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_ios/example/bin/zuraffa_auth_ios_example.dart`
- **Public Surface Covered**: `IosAuthChannel`, `IosAuthContext`, `IosAuthException`, `IosCredentialAuthProvider`, `IosKeychainPolicy`, `IosKeychainSessionStore`, `IosSecureCredentialProvider`
- **Scenario to Implement**: Inject a fake `ChannelInvoke` into `IosAuthChannel`, configure `IosKeychainPolicy` variants in `IosKeychainSessionStore`, exercise `IosAuthContext`, `IosCredentialAuthProvider`, and `IosSecureCredentialProvider` sign-in/refresh/sign-out flows, and trigger `IosAuthException` errors.
- **Assertions Required**:
  - Every `IosKeychainPolicy` option propagates accurately in Keychain write channel payloads.
  - `IosKeychainSessionStore` round-trips save/read/delete offline.
  - `IosAuthException` translates cleanly to typed `AppFailure`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `IosKeychainPolicy` serialization matches the expected wire string values.
  - Check behavior when Keychain read returns `null` (must yield empty session, not failure).

### REQ-09: `zuraffa_auth_macos` Adapter & Partition-Scoped Keychain Offline

- **Package & Barrel(s)**: `zuraffa_auth_macos` — `package:zuraffa_auth_macos/zuraffa_auth_macos.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_macos/example/bin/zuraffa_auth_macos_example.dart`
- **Public Surface Covered**: `MacosAuthChannel`, `MacosAuthContext`, `MacosAuthException`, `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosSecureCredentialProvider`
- **Scenario to Implement**: Inject a fake `ChannelInvoke` into `MacosAuthChannel`, construct `MacosAuthContext`, verify partition-scoped writes in `MacosKeychainSessionStore`, run `MacosCredentialAuthProvider` and `MacosSecureCredentialProvider` flows, and trigger `MacosAuthException` errors.
- **Assertions Required**:
  - Partition identifier/scope is included on macOS Keychain write/read/delete channel payloads.
  - `MacosCredentialAuthProvider` and `MacosSecureCredentialProvider` complete sign-in/refresh/sign-out offline.
  - `MacosAuthException` translates cleanly to typed `AppFailure`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify partition scoping isolates two distinct partition keys in the fake store map.
  - Check whether macOS channel error handling matches Android/iOS taxonomy.

### REQ-10: `zuraffa_auth_firebase` Adapter Channel & Gateway Offline

- **Package & Barrel(s)**: `zuraffa_auth_firebase` — `package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart`
- **Target Example File(s)**: `packages/zuraffa_auth_firebase/example/lib/main.dart`, `packages/zuraffa_auth_firebase/example/test/example_verification_test.dart`
- **Public Surface Covered**: `FirebaseAuthChannel`, `FirebasePluginsGateway` (plus re-exports: `CredentialStreamProvider`, `FirebaseAuthGateway`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod`)
- **Scenario to Implement**: Wire `FirebaseAuthChannel` and `FirebasePluginsGateway` against `TestDefaultBinaryMessengerBinding` mock handlers (with zero live Firebase initialization), execute anonymous/Google/Apple sign-in and credential stream events, trigger error responses, and verify all 5 re-exported symbols resolve directly from `package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart`.
- **Assertions Required**:
  - `FirebaseAuthChannel` and `FirebasePluginsGateway` produce valid typed results over mocked binary messenger responses.
  - Platform error responses map through `FirebaseAuthException` to `AppFailure`.
  - All 5 re-exported symbols from `zuraffa_auth` are accessible from `zuraffa_auth_firebase.dart`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify importing `package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart` works without calling `Firebase.initializeApp()` during unit/widget tests.
  - Confirm `FirebasePluginsGateway` does not throw raw `MissingPluginException` when channel errors are simulated.

### REQ-11: Example App Pub.dev Hygiene & End-to-End Verification

- **Package & Barrel(s)**: `zuraffa_auth` — `packages/zuraffa_auth/example` (plus `pubspec.yaml` and `README.md` across all 6 package examples)
- **Target Example File(s)**: `packages/zuraffa_auth/example/README.md`, `packages/zuraffa_auth/example/pubspec.yaml`, `packages/zuraffa_auth/example/test/example_verification_test.dart`
- **Public Surface Covered**: Full app-facing widget journey (`ZuraffaAuthExampleApp`, `DemoAuthProvider`, `AuthPage`) and pub.dev example metadata for all 6 publishable packages
- **Scenario to Implement**: Run `flutter test --concurrency=2` across the updated example verification suite; ensure `packages/zuraffa_auth/example/README.md` replaces the stale `AuthException` mention with `AuthFailures` / `AppFailure` and lists all 15 primary symbols; ensure each sibling `example/` has a valid `pubspec.yaml` (`publish_to: none` + `path: ../`) and `README.md`.
- **Assertions Required**:
  - Every publishable package's `example/pubspec.yaml` specifies `publish_to: none` and local `path:` dependency to its parent package.
  - `packages/zuraffa_auth/example` passes `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, and `flutter test --concurrency=2`.
  - Example runner prints `[PASS] REQ-01` through `[PASS] REQ-11` and ends with `ALL CHECKS PASSED`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `packages/zuraffa_auth/example/pubspec.yaml` comment matches its actual `resolution: workspace` setup.
  - Confirm no stale `zuraffa_core` version drift exists across any sibling `example/pubspec.yaml`.

## 5. Public API Coverage Accounting

| Package | Barrel | Total Symbols | Primary Symbols | Zorphy Companions (Parents) | Covered by REQs | Unaccounted |
| ------- | ------ | ------------- | --------------- | --------------------------- | --------------- | ----------- |
| `zuraffa_auth` | `zuraffa_auth.dart` | 29 | 15 | 14 (3: `AuthIdentity`, `AuthSession`, `AuthToken`) | `REQ-01..REQ-04`, `REQ-11` | `0` |
| `zuraffa_auth_platform_interface` | `zuraffa_auth_platform_interface.dart` | 8 | 8 | 0 (0) | `REQ-05..REQ-06` | `0` |
| `zuraffa_auth_android` | `zuraffa_auth_android.dart` | 6 | 6 | 0 (0) | `REQ-07` | `0` |
| `zuraffa_auth_ios` | `zuraffa_auth_ios.dart` | 7 | 7 | 0 (0) | `REQ-08` | `0` |
| `zuraffa_auth_macos` | `zuraffa_auth_macos.dart` | 6 | 6 | 0 (0) | `REQ-09` | `0` |
| `zuraffa_auth_firebase` | `zuraffa_auth_firebase.dart` | 2 (+5 re-exports) | 2 | 0 (0) | `REQ-10` | `0` |

## 6. Gap & Workaround Log

Appended in real time by `package-example-build` whenever a real package or ecosystem misfire is discovered and filed via `/oracle-create-issue`.

| Req ID | Owning Repo | Misfire Summary | Issue (`/oracle-create-issue`) | Workaround / Status |
| ------ | ----------- | --------------- | ------------------------------ | ------------------- |
| REQ-11 | `arrrrny/zuraffa_auth` | `zuraffa_auth` endorses `default_package: zuraffa_auth_android/ios/macos`, but those 3 siblings are pure-Dart packages without `flutter.plugin.implements: zuraffa_auth`, causing repeated Flutter plugin warnings on every `pub get`/`analyze`/`test` | https://github.com/arrrrny/zuraffa_auth/issues/65 | Fixed by feat/issue-65: facade `default_package` endorsements removed (siblings are pure-Dart adapters by design); workaround entry removed; examples keep explicit path deps |
