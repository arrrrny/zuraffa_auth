# Traceability: 004-ios-auth-adapter

Coverage proof for `zfa tdd plan` (bug #846): every FR/AC requirement statement maps to a behavior row or an explicit manual declaration. Verify re-checks the hash — a spec edited after plan is drift (exit 3, re-plan required).

<!-- tdd:traceability
spec-hash: sha256:ad07db3b69a2aa0cea8d93c0f29308ca3e2355fb2d683d58e3e66215cb990a08
statements: 13
automated: 13
manual: 0
open-gaps: 0
-->

| requirement | line | statement | behavior | status |
| --- | --- | --- | --- | --- |
| AC-1 | 24 | 1. **Given** a scripted iOS channel returning an authorization payload, **When** an app signs in through `IosCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `IosKeychainSessionStore` with the declared accessibility policy attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end. | A1 | automated |
| AC-2 | 26 | 2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw exception and never a crash. | A2 | automated |
| AC-3 | 28 | 3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`. | A3 | automated |
| FR-001 | 33 | - **FR-001**: `IosAuthChannel` MUST wrap every platform call in the envelope | U1 | automated |
| FR-002 | 39 | - **FR-002**: The error taxonomy MUST map native codes to typed failures: | U2 | automated |
| FR-003 | 45 | - **FR-003**: A channel call exceeding the configured timeout window MUST | U3 | automated |
| FR-004 | 49 | - **FR-004**: `IosCredentialAuthProvider.signIn` MUST invoke `authorize` with | U4 | automated |
| FR-005 | 55 | - **FR-005**: `IosCredentialAuthProvider.refresh` MUST invoke | U5 | automated |
| FR-006 | 58 | - **FR-006**: `IosCredentialAuthProvider.signOut` MUST be best-effort: it | U6 | automated |
| FR-007 | 62 | - **FR-007**: `IosKeychainSessionStore` MUST persist a `PortableSession` as | U7 | automated |
| FR-008 | 68 | - **FR-008**: The accessibility policy MUST be declared and validated: the | U8 | automated |
| FR-009 | 73 | - **FR-009**: The store MUST satisfy the `SessionPort` contract: a corrupted | U9 | automated |
| FR-010 | 78 | - **FR-010**: `registerIosAuthDependencies` MUST register the iOS provider | U10 | automated |

