# Test List: 003-android-auth-adapter

> Driven to completion 2026-09-09. Every behavior was executed against
> `packages/zuraffa_auth_android/test/android_auth_adapter_test.dart` — the
> U-groups and the acceptance journeys are one suite per the root package
> convention; contract behaviors (contract:A1..A9) are proven by the same
> groups, each asserting one declared method's contract over the scripted
> channel.

## Outer loop: acceptance behaviors

One per acceptance criterion in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| A1 | it receives the mapped typed `AuthResult`, the session persists through `AndroidSecureSessionStore`, and a fresh store instance restores it — the sign-in → persist → restore journey end to end. | AC-1 | DONE |
| A2 | the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw `PlatformException`-style string and never a crash. | AC-2 | DONE |
| A3 | the user is still signed in through `restore`. | AC-3 | DONE |

## Outer loop: widget behaviors

UI acceptance scenarios (bug #830): asserted through a testWidgets pair — a view-builder subject stub plus a widget test that pumps the view and asserts the scenario.

The `kind` cell is the finder-kind taxonomy (issue #1140): the scenario verbs' predicted assertion classes — presence, absence, route-outcome, enabled-state, sequence — or `none` when no finder is derivable. `zfa tdd gen` selects the assertion template by it and refuses a row whose kind column drifted from the scenario prose; verify-red's kind gate (issue #959/#964) certifies on the same vocabulary.

| id | behavior | kind | traces | state |
| -- | -------- | ---- | ------ | ----- |

## Inner loop: unit behaviors

One per functional requirement in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| U1 | `AndroidAuthChannel` MUST wrap every platform call in the | FR-001, AndroidAuthChannel.call | DONE |
| U2 | The error taxonomy MUST map native codes to typed failures: | FR-002, AndroidAuthChannel.call | DONE |
| U3 | A channel call exceeding the configured timeout window MUST | FR-003, AndroidAuthChannel.call | DONE |
| U4 | `AndroidCredentialAuthProvider.signIn` MUST invoke | FR-004, AndroidCredentialAuthProvider.signIn | DONE |
| U5 | `AndroidCredentialAuthProvider.refresh` MUST invoke | FR-005, AndroidCredentialAuthProvider.refresh | DONE |
| U6 | `AndroidCredentialAuthProvider.signOut` MUST be best-effort: | FR-006, AndroidCredentialAuthProvider.signOut | DONE |
| U7 | `AndroidSecureSessionStore` MUST persist a `PortableSession` as | FR-007, AndroidSecureSessionStore.save, AndroidSecureSessionStore.load | DONE |
| U8 | The store MUST satisfy the `SessionPort` contract: a corrupted | FR-008, AndroidSecureSessionStore.load, AndroidSecureSessionStore.list, AndroidSecureSessionStore.delete | DONE |
| U9 | `registerAndroidAuthDependencies` MUST register the Android | FR-009, registerAndroidAuthDependencies.register | DONE |

## Contract loop: contract behaviors

One per declared entity method, controller method and usecase in `spec.md` Layer Contracts (issue #1007). A contract test proves the implementation satisfies the DECLARED contract — a failing contract test is BLOCKED (never RED) and blocks the cycle from proceeding to GREEN.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| contract:A1 | AndroidAuthChannel.call(String, Map<String, Object?>) -> Future<Map<String, Object?>?> (interface method contract) | AndroidAuthChannel.call | DONE |
| contract:A2 | registerAndroidAuthDependencies.register(GetIt, {AndroidAuthChannel}, {AndroidAuthContext}, {Duration}) -> void (interface method contract) | registerAndroidAuthDependencies.register | DONE |
| contract:A3 | AndroidCredentialAuthProvider.signIn(AuthCredentials) -> Future<AuthResult> (usecase contract) | AndroidCredentialAuthProvider.signIn | DONE |
| contract:A4 | AndroidCredentialAuthProvider.refresh(AuthToken) -> Future<AuthToken> (usecase contract) | AndroidCredentialAuthProvider.refresh | DONE |
| contract:A5 | AndroidCredentialAuthProvider.signOut(AuthToken) -> Future<void> (usecase contract) | AndroidCredentialAuthProvider.signOut | DONE |
| contract:A6 | AndroidSecureSessionStore.save(PortableSession) -> Future<void> (usecase contract) | AndroidSecureSessionStore.save | DONE |
| contract:A7 | AndroidSecureSessionStore.load(String) -> Future<PortableSession?> (usecase contract) | AndroidSecureSessionStore.load | DONE |
| contract:A8 | AndroidSecureSessionStore.list() -> Future<List<PortableSession>> (usecase contract) | AndroidSecureSessionStore.list | DONE |
| contract:A9 | AndroidSecureSessionStore.delete(String) -> Future<bool> (usecase contract) | AndroidSecureSessionStore.delete | DONE |

## Key entities

| entity | fields | purpose |
| ------ | ------ | ------- |
| AndroidAuthContext | packageName: String, signatureHash: String | Android app identity metadata merged into every channel request |
| AndroidAuthException | code: String, message: String, recoverable: bool | The typed native failure (code preserved verbatim for unknown codes) |
| AuthToken | accessToken: String, refreshToken: String?, tokenType: String, expiresAt: int?, scope: String? | The zuraffa_auth token bundle the provider maps channel payloads into |

## Layer contracts

### Function

- `AndroidAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerAndroidAuthDependencies`: `register(GetIt, {AndroidAuthChannel}, {AndroidAuthContext}, {Duration}) -> void`
### Domain

- `AndroidCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `AndroidSecureSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

## Routing provenance

Per-behavior routing decisions (issue #951): what each decision consulted — a declared marker/contract row, or the labeled legacy fallback to migrate.

route: A1 -> acceptance lane [declared: type marker, spec line 27]
route: A2 -> acceptance lane [declared: type marker, spec line 29]
route: A3 -> acceptance lane [declared: type marker, spec line 31]
route: U1 -> unit lane (func surface) [declared: contract row: AndroidAuthChannel, spec line 82]
route: U2 -> unit lane (func surface) [declared: contract row: AndroidAuthChannel, spec line 82]
route: U3 -> unit lane (func surface) [declared: contract row: AndroidAuthChannel, spec line 82]
route: U4 -> unit lane [declared: contract row: AndroidCredentialAuthProvider, spec line 86]
route: U5 -> unit lane [declared: contract row: AndroidCredentialAuthProvider, spec line 86]
route: U6 -> unit lane [declared: contract row: AndroidCredentialAuthProvider, spec line 86]
route: U7 -> unit lane [declared: contract row: AndroidSecureSessionStore, spec line 87]
route: U8 -> unit lane [declared: contract row: AndroidSecureSessionStore, spec line 87]
route: U9 -> unit lane (func surface) [declared: contract row: registerAndroidAuthDependencies, spec line 83]
route: contract:A1 -> contract lane [declared: AndroidAuthChannel]
route: contract:A2 -> contract lane [declared: registerAndroidAuthDependencies]
route: contract:A3 -> contract lane [declared: AndroidCredentialAuthProvider]
route: contract:A4 -> contract lane [declared: AndroidCredentialAuthProvider]
route: contract:A5 -> contract lane [declared: AndroidCredentialAuthProvider]
route: contract:A6 -> contract lane [declared: AndroidSecureSessionStore]
route: contract:A7 -> contract lane [declared: AndroidSecureSessionStore]
route: contract:A8 -> contract lane [declared: AndroidSecureSessionStore]
route: contract:A9 -> contract lane [declared: AndroidSecureSessionStore]

