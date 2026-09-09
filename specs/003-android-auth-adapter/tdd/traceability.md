# Traceability: 003-android-auth-adapter

Coverage proof for `zfa tdd plan` (bug #846): every FR/AC requirement statement maps to a behavior row or an explicit manual declaration. Verify re-checks the hash — a spec edited after plan is drift (exit 3, re-plan required).

<!-- tdd:traceability
spec-hash: sha256:efb126e80ac113c257c44ff528f1d69423f10cad204684c876eb05331e7a9b87
statements: 12
automated: 12
manual: 0
open-gaps: 0
-->

| requirement | line | statement | behavior | status |
| --- | --- | --- | --- | --- |
| AC-1 | 26 | 1. **Given** a scripted Android channel returning a credential payload, **When** an app signs in through `AndroidCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `AndroidSecureSessionStore`, and a fresh store instance restores it — the sign-in → persist → restore journey end to end. | A1 | automated |
| AC-2 | 28 | 2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw `PlatformException`-style string and never a crash. | A2 | automated |
| AC-3 | 30 | 3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`. | A3 | automated |
| FR-001 | 35 | - **FR-001**: `AndroidAuthChannel` MUST wrap every platform call in the | U1 | automated |
| FR-002 | 41 | - **FR-002**: The error taxonomy MUST map native codes to typed failures: | U2 | automated |
| FR-003 | 47 | - **FR-003**: A channel call exceeding the configured timeout window MUST | U3 | automated |
| FR-004 | 51 | - **FR-004**: `AndroidCredentialAuthProvider.signIn` MUST invoke | U4 | automated |
| FR-005 | 57 | - **FR-005**: `AndroidCredentialAuthProvider.refresh` MUST invoke | U5 | automated |
| FR-006 | 60 | - **FR-006**: `AndroidCredentialAuthProvider.signOut` MUST be best-effort: | U6 | automated |
| FR-007 | 64 | - **FR-007**: `AndroidSecureSessionStore` MUST persist a `PortableSession` as | U7 | automated |
| FR-008 | 69 | - **FR-008**: The store MUST satisfy the `SessionPort` contract: a corrupted | U8 | automated |
| FR-009 | 74 | - **FR-009**: `registerAndroidAuthDependencies` MUST register the Android | U9 | automated |

