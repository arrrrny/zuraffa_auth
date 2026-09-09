# Test List: 004-ios-auth-adapter

> Driven to completion 2026-09-09. Every behavior was executed against
> `packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart`; contract
> behaviors (contract:A1..A9) are proven by the same groups, each asserting
> one declared method's contract over the scripted channel.

## Outer loop: acceptance behaviors

One per acceptance criterion in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| A1 | it receives the mapped typed `AuthResult`, the session persists through `IosKeychainSessionStore` with the declared accessibility policy attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end. | AC-1 | DONE |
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
| U1 | `IosAuthChannel` MUST wrap every platform call in the envelope | FR-001, IosAuthChannel.call | DONE |
| U2 | The error taxonomy MUST map native codes to typed failures: | FR-002, IosAuthChannel.call | DONE |
| U3 | A channel call exceeding the configured timeout window MUST | FR-003, IosAuthChannel.call | DONE |
| U4 | `IosCredentialAuthProvider.signIn` MUST invoke `authorize` with | FR-004, IosCredentialAuthProvider.signIn | DONE |
| U5 | `IosCredentialAuthProvider.refresh` MUST invoke | FR-005, IosCredentialAuthProvider.refresh | DONE |
| U6 | `IosCredentialAuthProvider.signOut` MUST be best-effort: it | FR-006, IosCredentialAuthProvider.signOut | DONE |
| U7 | `IosKeychainSessionStore` MUST persist a `PortableSession` as | FR-007, IosKeychainSessionStore.save, IosKeychainSessionStore.load | DONE |
| U8 | The accessibility policy MUST be declared and validated: the | FR-008, IosKeychainSessionStore.save | DONE |
| U9 | The store MUST satisfy the `SessionPort` contract: a corrupted | FR-009, IosKeychainSessionStore.load, IosKeychainSessionStore.list, IosKeychainSessionStore.delete | DONE |
| U10 | `registerIosAuthDependencies` MUST register the iOS provider | FR-010, registerIosAuthDependencies.register | DONE |

## Contract loop: contract behaviors

One per declared entity method, controller method and usecase in `spec.md` Layer Contracts (issue #1007). A contract test proves the implementation satisfies the DECLARED contract — a failing contract test is BLOCKED (never RED) and blocks the cycle from proceeding to GREEN.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| contract:A1 | IosAuthChannel.call(String, Map<String, Object?>) -> Future<Map<String, Object?>?> (interface method contract) | IosAuthChannel.call | DONE |
| contract:A2 | registerIosAuthDependencies.register(GetIt, {IosAuthChannel}, {IosAuthContext}, {Duration}, {IosKeychainPolicy}) -> void (interface method contract) | registerIosAuthDependencies.register | DONE |
| contract:A3 | IosCredentialAuthProvider.signIn(AuthCredentials) -> Future<AuthResult> (usecase contract) | IosCredentialAuthProvider.signIn | DONE |
| contract:A4 | IosCredentialAuthProvider.refresh(AuthToken) -> Future<AuthToken> (usecase contract) | IosCredentialAuthProvider.refresh | DONE |
| contract:A5 | IosCredentialAuthProvider.signOut(AuthToken) -> Future<void> (usecase contract) | IosCredentialAuthProvider.signOut | DONE |
| contract:A6 | IosKeychainSessionStore.save(PortableSession) -> Future<void> (usecase contract) | IosKeychainSessionStore.save | DONE |
| contract:A7 | IosKeychainSessionStore.load(String) -> Future<PortableSession?> (usecase contract) | IosKeychainSessionStore.load | DONE |
| contract:A8 | IosKeychainSessionStore.list() -> Future<List<PortableSession>> (usecase contract) | IosKeychainSessionStore.list | DONE |
| contract:A9 | IosKeychainSessionStore.delete(String) -> Future<bool> (usecase contract) | IosKeychainSessionStore.delete | DONE |

## Key entities

| entity | fields | purpose |
| ------ | ------ | ------- |
| IosAuthContext | bundleId: String, teamId: String | iOS app identity metadata merged into every channel request |
| IosAuthException | code: String, message: String, recoverable: bool | The typed native failure (code preserved verbatim for unknown codes) |
| IosKeychainPolicy | value: String | The declared accessibility policy attached to every Keychain write |

## Layer contracts

### Function

- `IosAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerIosAuthDependencies`: `register(GetIt, {IosAuthChannel}, {IosAuthContext}, {Duration}, {IosKeychainPolicy}) -> void`
### Domain

- `IosCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `IosKeychainSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

## Routing provenance

Per-behavior routing decisions (issue #951): what each decision consulted — a declared marker/contract row, or the labeled legacy fallback to migrate.

route: A1 -> acceptance lane [declared: type marker, spec line 25]
route: A2 -> acceptance lane [declared: type marker, spec line 27]
route: A3 -> acceptance lane [declared: type marker, spec line 29]
route: U1 -> unit lane (func surface) [declared: contract row: IosAuthChannel, spec line 87]
route: U2 -> unit lane (func surface) [declared: contract row: IosAuthChannel, spec line 87]
route: U3 -> unit lane (func surface) [declared: contract row: IosAuthChannel, spec line 87]
route: U4 -> unit lane [declared: contract row: IosCredentialAuthProvider, spec line 91]
route: U5 -> unit lane [declared: contract row: IosCredentialAuthProvider, spec line 91]
route: U6 -> unit lane [declared: contract row: IosCredentialAuthProvider, spec line 91]
route: U7 -> unit lane [declared: contract row: IosKeychainSessionStore, spec line 92]
route: U8 -> unit lane [declared: contract row: IosKeychainSessionStore, spec line 92]
route: U9 -> unit lane [declared: contract row: IosKeychainSessionStore, spec line 92]
route: U10 -> unit lane (func surface) [declared: contract row: registerIosAuthDependencies, spec line 88]
route: contract:A1 -> contract lane [declared: IosAuthChannel]
route: contract:A2 -> contract lane [declared: registerIosAuthDependencies]
route: contract:A3 -> contract lane [declared: IosCredentialAuthProvider]
route: contract:A4 -> contract lane [declared: IosCredentialAuthProvider]
route: contract:A5 -> contract lane [declared: IosCredentialAuthProvider]
route: contract:A6 -> contract lane [declared: IosKeychainSessionStore]
route: contract:A7 -> contract lane [declared: IosKeychainSessionStore]
route: contract:A8 -> contract lane [declared: IosKeychainSessionStore]
route: contract:A9 -> contract lane [declared: IosKeychainSessionStore]

