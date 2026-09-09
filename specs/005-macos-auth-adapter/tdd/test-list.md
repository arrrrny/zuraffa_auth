# Test List: 005-macos-auth-adapter

> Driven to completion 2026-09-09. Every behavior was executed against
> `packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart`; contract
> behaviors (contract:A1..A9) are proven by the same groups, each asserting
> one declared method's contract over the scripted channel.

## Outer loop: acceptance behaviors

One per acceptance criterion in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| A1 | it receives the mapped typed `AuthResult`, the session persists through `MacosKeychainSessionStore` with the data-protection flag and partition attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end. | AC-1 | DONE |
| A2 | the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw exception and never a crash. | AC-2 | DONE |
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
| U1 | `MacosAuthChannel` MUST wrap every platform call in the envelope | FR-001, MacosAuthChannel.call | DONE |
| U2 | The error taxonomy MUST map native codes to typed failures: | FR-002, MacosAuthChannel.call | DONE |
| U3 | A channel call exceeding the configured timeout window MUST | FR-003, MacosAuthChannel.call | DONE |
| U4 | `MacosCredentialAuthProvider.signIn` MUST invoke `authorize` | FR-004, MacosCredentialAuthProvider.signIn | DONE |
| U5 | `MacosCredentialAuthProvider.refresh` MUST invoke | FR-005, MacosCredentialAuthProvider.refresh | DONE |
| U6 | `MacosCredentialAuthProvider.signOut` MUST be best-effort: it | FR-006, MacosCredentialAuthProvider.signOut | DONE |
| U7 | `MacosKeychainSessionStore` MUST persist a `PortableSession` as | FR-007, MacosKeychainSessionStore.save, MacosKeychainSessionStore.load | DONE |
| U8 | The store's keychain flavor MUST be declared and explicit: | FR-008, MacosKeychainSessionStore.save, MacosCredentialAuthProvider.signIn | DONE |
| U9 | The store MUST satisfy the `SessionPort` contract: a corrupted | FR-009, MacosKeychainSessionStore.load, MacosKeychainSessionStore.list, MacosKeychainSessionStore.delete | DONE |
| U10 | `registerMacosAuthDependencies` MUST register the macOS | FR-010, registerMacosAuthDependencies.register | DONE |

## Contract loop: contract behaviors

One per declared entity method, controller method and usecase in `spec.md` Layer Contracts (issue #1007). A contract test proves the implementation satisfies the DECLARED contract — a failing contract test is BLOCKED (never RED) and blocks the cycle from proceeding to GREEN.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| contract:A1 | MacosAuthChannel.call(String, Map<String, Object?>) -> Future<Map<String, Object?>?> (interface method contract) | MacosAuthChannel.call | DONE |
| contract:A2 | registerMacosAuthDependencies.register(GetIt, {MacosAuthChannel}, {MacosAuthContext}, {Duration}, {bool}) -> void (interface method contract) | registerMacosAuthDependencies.register | DONE |
| contract:A3 | MacosCredentialAuthProvider.signIn(AuthCredentials) -> Future<AuthResult> (usecase contract) | MacosCredentialAuthProvider.signIn | DONE |
| contract:A4 | MacosCredentialAuthProvider.refresh(AuthToken) -> Future<AuthToken> (usecase contract) | MacosCredentialAuthProvider.refresh | DONE |
| contract:A5 | MacosCredentialAuthProvider.signOut(AuthToken) -> Future<void> (usecase contract) | MacosCredentialAuthProvider.signOut | DONE |
| contract:A6 | MacosKeychainSessionStore.save(PortableSession) -> Future<void> (usecase contract) | MacosKeychainSessionStore.save | DONE |
| contract:A7 | MacosKeychainSessionStore.load(String) -> Future<PortableSession?> (usecase contract) | MacosKeychainSessionStore.load | DONE |
| contract:A8 | MacosKeychainSessionStore.list() -> Future<List<PortableSession>> (usecase contract) | MacosKeychainSessionStore.list | DONE |
| contract:A9 | MacosKeychainSessionStore.delete(String) -> Future<bool> (usecase contract) | MacosKeychainSessionStore.delete | DONE |

## Key entities

| entity | fields | purpose |
| ------ | ------ | ------- |
| MacosAuthContext | bundleId: String, teamId: String | macOS app identity metadata merged into every channel request |
| MacosAuthException | code: String, message: String, recoverable: bool | The typed native failure (code preserved verbatim for unknown codes) |
| AuthToken | accessToken: String, refreshToken: String?, tokenType: String, expiresAt: int?, scope: String? | The zuraffa_auth token bundle the provider maps channel payloads into |

## Layer contracts

### Function

- `MacosAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerMacosAuthDependencies`: `register(GetIt, {MacosAuthChannel}, {MacosAuthContext}, {Duration}, {bool}) -> void`
### Domain

- `MacosCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `MacosKeychainSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

## Routing provenance

Per-behavior routing decisions (issue #951): what each decision consulted — a declared marker/contract row, or the labeled legacy fallback to migrate.

route: A1 -> acceptance lane [declared: type marker, spec line 25]
route: A2 -> acceptance lane [declared: type marker, spec line 27]
route: A3 -> acceptance lane [declared: type marker, spec line 29]
route: U1 -> unit lane (func surface) [declared: contract row: MacosAuthChannel, spec line 88]
route: U2 -> unit lane (func surface) [declared: contract row: MacosAuthChannel, spec line 88]
route: U3 -> unit lane (func surface) [declared: contract row: MacosAuthChannel, spec line 88]
route: U4 -> unit lane [declared: contract row: MacosCredentialAuthProvider, spec line 92]
route: U5 -> unit lane [declared: contract row: MacosCredentialAuthProvider, spec line 92]
route: U6 -> unit lane [declared: contract row: MacosCredentialAuthProvider, spec line 92]
route: U7 -> unit lane [declared: contract row: MacosKeychainSessionStore, spec line 93]
route: U8 -> unit lane [declared: contract row: MacosKeychainSessionStore, spec line 93]
route: U9 -> unit lane [declared: contract row: MacosKeychainSessionStore, spec line 93]
route: U10 -> unit lane (func surface) [declared: contract row: registerMacosAuthDependencies, spec line 89]
route: contract:A1 -> contract lane [declared: MacosAuthChannel]
route: contract:A2 -> contract lane [declared: registerMacosAuthDependencies]
route: contract:A3 -> contract lane [declared: MacosCredentialAuthProvider]
route: contract:A4 -> contract lane [declared: MacosCredentialAuthProvider]
route: contract:A5 -> contract lane [declared: MacosCredentialAuthProvider]
route: contract:A6 -> contract lane [declared: MacosKeychainSessionStore]
route: contract:A7 -> contract lane [declared: MacosKeychainSessionStore]
route: contract:A8 -> contract lane [declared: MacosKeychainSessionStore]
route: contract:A9 -> contract lane [declared: MacosKeychainSessionStore]

