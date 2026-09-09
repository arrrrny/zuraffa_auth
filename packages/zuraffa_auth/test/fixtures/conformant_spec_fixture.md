**Template Version**: `zuraffa-1.0`

# Spec: conformance fixture

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sign in (Priority: P1)

A user signs in and the session persists.

**Acceptance Scenarios**:

1. **Given** no session, **When** the user signs in, **Then** the session persists
   **Type**: acceptance

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `AuthService.signIn` MUST authenticate against the provider
  registered under the requested id and persist through the `SessionPort`.
  traces: AuthService, SessionPort

## Layer Contracts

**Function**:
- `AuthService`: `signIn(String, AuthCredentials) -> Future<AuthSession>`, `signOut() -> Future<void>`
- `registerAuthDependencies`: `register(GetIt, {SessionPort}) -> void`

**Domain**:
- `AuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`
- `SessionPort`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `delete(String) -> Future<bool>`

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| AuthToken | `access: String`, `refresh: String` | token bundle |
| AuthIdentity | `id: String`, `email: String?` | canonical identity |
| AuthSession | `token: AuthToken`, `identity: AuthIdentity` | persisted session |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sign-in completes and the session survives a restart.

## Assumptions

- Single-session v1.
