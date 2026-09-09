# Traceability: 005-macos-auth-adapter

Coverage proof for `zfa tdd plan` (bug #846): every FR/AC requirement statement maps to a behavior row or an explicit manual declaration. Verify re-checks the hash — a spec edited after plan is drift (exit 3, re-plan required).

<!-- tdd:traceability
spec-hash: sha256:d9d567bad0a121564a941bb15d6ef8ce5520f01a3a7d23f8f95d80e39c990259
statements: 13
automated: 13
manual: 0
open-gaps: 0
-->

| requirement | line | statement | behavior | status |
| --- | --- | --- | --- | --- |
| AC-1 | 24 | 1. **Given** a scripted macOS channel returning an authorization payload, **When** an app signs in through `MacosCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `MacosKeychainSessionStore` with the data-protection flag and partition attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end. | A1 | automated |
| AC-2 | 26 | 2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw exception and never a crash. | A2 | automated |
| AC-3 | 28 | 3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`. | A3 | automated |
| FR-001 | 33 | - **FR-001**: `MacosAuthChannel` MUST wrap every platform call in the envelope | U1 | automated |
| FR-002 | 39 | - **FR-002**: The error taxonomy MUST map native codes to typed failures: | U2 | automated |
| FR-003 | 46 | - **FR-003**: A channel call exceeding the configured timeout window MUST | U3 | automated |
| FR-004 | 50 | - **FR-004**: `MacosCredentialAuthProvider.signIn` MUST invoke `authorize` | U4 | automated |
| FR-005 | 56 | - **FR-005**: `MacosCredentialAuthProvider.refresh` MUST invoke | U5 | automated |
| FR-006 | 59 | - **FR-006**: `MacosCredentialAuthProvider.signOut` MUST be best-effort: it | U6 | automated |
| FR-007 | 63 | - **FR-007**: `MacosKeychainSessionStore` MUST persist a `PortableSession` as | U7 | automated |
| FR-008 | 68 | - **FR-008**: The store's keychain flavor MUST be declared and explicit: | U8 | automated |
| FR-009 | 74 | - **FR-009**: The store MUST satisfy the `SessionPort` contract: a corrupted | U9 | automated |
| FR-010 | 79 | - **FR-010**: `registerMacosAuthDependencies` MUST register the macOS | U10 | automated |

