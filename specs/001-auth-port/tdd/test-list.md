---
feature: 001-auth-port
loop: inside-out # service library; the public API is the test surface
profile: .specify/memory/tdd-profile.md # dart stack profile (dart test)
spec_criteria: 8 # the 8 FRs (FR-001..FR-008) act as the criteria
planned_at: 1d5bc4c # short SHA the list was derived from (master)
updated_at: 1d5bc4c
suite_baseline: green # 12/12 at planning (11 shipped tests + init's bootstrap smoke) after the pubspec override fix
---

# Test List: 001-auth-port

> Derived from `spec.md`. The feature is **brownfield**: the service shipped
> with `1d5bc4c` carrying 11 tests (sign-in happy/typed, restore, basic
> auto-refresh, sign-out, portability JSON — see `test/auth_test.dart`). Every
> behavior below is **additive gap coverage** over the untested surface,
> written test-first per the repo's TDD workflow, in
> `test/auth_service_suite_test.dart` (the shipped suite is untouched). Because
> the implementation already exists, each cycle's honest-red is validated the
> way spec `001-method-channel-port`'s cycles were: where a test passes on
> first run, a deliberate mutant is injected into the subject, the test is
> observed failing via the profile's single command
> (`dart test test/auth_service_suite_test.dart --plain-name "<id>:"`), and the
> mutant is reverted (recorded in the cycle log).

## Outer loop: acceptance behaviors

None. `inside-out` library — the public API (`AuthService`, `AuthProvider`,
`registerAuthDependencies`, the generated entities) is the test surface; there
is no user-visible outer loop.

## Inner loop: unit behaviors

Grouped by the behavior area from the implementation that owns them.

### Forced + failed refresh — `lib/src/auth_service.dart` (FR-002, FR-003)

| id | behavior                                                                                          | traces          | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | --------------- | ------- | ------- | ---- |
| U1  | `refreshNow` returns a session carrying the provider's fresh token and persists it back            | FR-002, FR-005  | example | PENDING | `test/auth_service_suite_test.dart` |
| U2  | `currentSession` refreshes at the exact window boundary (`now + window == expiresAt`)              | FR-002          | example | PENDING | `test/auth_service_suite_test.dart` |
| U3  | a token with `expiresAt == null` is never refreshed, whatever the window                            | FR-002          | example | PENDING | `test/auth_service_suite_test.dart` |
| U4  | `currentSession` propagates `refresh_failed` when the provider rejects the refresh token           | FR-003          | example | PENDING | `test/auth_service_suite_test.dart` |
| U5  | `refreshNow` propagates `refresh_failed` when the provider rejects the refresh token               | FR-003          | example | PENDING | `test/auth_service_suite_test.dart` |
| U6  | refreshing a persisted session whose provider is no longer registered raises `unknown_provider`    | FR-003          | example | PENDING | `test/auth_service_suite_test.dart` |

### Best-effort sign-out — `lib/src/auth_service.dart` (FR-004)

| id | behavior                                                                                          | traces | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | ------ | ------- | ------- | ---- |
| U7  | `signOut` still clears the persisted session when the provider's revoke throws                      | FR-004 | example | PENDING | `test/auth_service_suite_test.dart` |
| U8  | `signOut` with a persisted session whose provider is missing skips the revoke but still clears      | FR-004 | example | PENDING | `test/auth_service_suite_test.dart` |

### Persistence + default store — `lib/src/auth_service.dart` (FR-005)

| id | behavior                                                                                          | traces | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | ------ | ------- | ------- | ---- |
| U9  | with no injected store, sign-in persists to the in-memory default and `restore` returns the session | FR-005 | example | PENDING | `test/auth_service_suite_test.dart` |
| U10 | default-constructed services get isolated in-memory stores — a second service cannot see the first's session | FR-005 | example | PENDING | `test/auth_service_suite_test.dart` |
| U11 | re-signing in replaces the previously persisted session (still exactly one stored session)          | FR-005, FR-006 | example | PENDING | `test/auth_service_suite_test.dart` |
| U12 | a stored session whose payload lacks the `authJson` entry reads as signed out                       | FR-005 | example | PENDING | `test/auth_service_suite_test.dart` |
| U13 | a corrupted `authJson` payload surfaces the decode error instead of silently reading signed-out     | FR-005 | example | PENDING | `test/auth_service_suite_test.dart` |

### Canonical identity mapping — `lib/src/auth_service.dart` (FR-006)

| id | behavior                                                                                          | traces | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | ------ | ------- | ------- | ---- |
| U14 | session id is `auth-<providerId>-<subject>` and `displayName` falls back to the subject             | FR-006 | example | PENDING | `test/auth_service_suite_test.dart` |
| U15 | refresh bumps `updatedAt` to the current clock and keeps `createdAt`                                | FR-006, FR-002 | example | PENDING | `test/auth_service_suite_test.dart` |

### Entity contracts — generated zorphy models (FR-007)

| id | behavior                                                                                          | traces | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | ------ | ------- | ------- | ---- |
| U16 | `AuthSession` (with token + identity) round-trips `toJson` → `fromJson` preserving every field      | FR-007 | example | PENDING | `test/auth_service_suite_test.dart` |
| U17 | `copyWith` replaces only the given fields, and equality is field-based                              | FR-007 | example | PENDING | `test/auth_service_suite_test.dart` |

### Composition root — `lib/src/auth_service.dart` (FR-008)

| id | behavior                                                                                          | traces | kind    | state   | test |
| --- | ------------------------------------------------------------------------------------------------- | ------ | ------- | ------- | ---- |
| U18 | `registerAuthDependencies` registers a lazy singleton — repeated resolution yields the same instance | FR-008 | example | PENDING | `test/auth_service_suite_test.dart` |

## Coverage notes

- FR-001 is pinned by the shipped suite (`test/auth_test.dart` groups
  `signIn`, `restore`): provider-mediated sign-in, typed
  `invalid_credentials`/`unknown_provider`, failed sign-ins persist nothing,
  restart survival. Additive scope deliberately does not duplicate it.
- FR-002/FR-003's basic auto-refresh path (expired → refreshed + persisted)
  is pinned by the shipped `token refresh` group; U1–U6 pin the boundary,
  the null-expiry escape, and every typed failure path.
- FR-004's happy path is pinned by the shipped `signOut` group; U7–U8 pin
  the best-effort guarantees under provider failure/absence.
- FR-005's plain-JSON portability is pinned by the shipped `portability`
  group; U9–U13 pin the default store, replacement, and shape-mismatch
  semantics.
