# Cycle Log: 001-auth-port

Append only. Newest last. Every entry's `red` block is the evidence that the
test existed and was observed failing (or, for brownfield, that the behavior's
test kills its deliberate mutant) before the behavior was counted. The feature
is brownfield — the service shipped with `1d5bc4c` carrying 11 tests — so every
cycle below is additive gap coverage whose honest red is established with a
deliberate mutant injected into the subject, observed failing via the profile's
single command (`dart test test/auth_service_suite_test.dart --plain-name
"<id>:"`), then reverted. Machine-readable matrix: `tdd/mutant-run.md
(18/18 KILLED, 0 SURVIVED)`.

## Baseline

- suite: `dart test` -> 11 passed (the shipped `test/auth_test.dart`)
- dependency state: the tree did not version-solve at all — `zuraffa_session`
  (path) declares hosted `zuraffa: ^6.0.0` while this package declares
  `zuraffa: path: ../zuraffa`. Unified via `dependency_overrides` on the
  local path checkout first (see the repo's misfire issues; the fix commit
  precedes this feature's commits).
- `zfa tdd init` (Dart mode) then ensured the baseline: profile,
  `dart_test.yaml`, bootstrap smoke test, `coverage` + `mutation_test`
  dev_dependencies. The generated `mutation_test: ^1.0.0` pin was raised to
  `^1.8.0` (the zfa toolchain's `MutationVerifier` parses v1.8.0+ report
  formats) and the profile's command bullets were repaired (stray trailing
  quotes).
- after fixes: `dart pub get` resolves, `dart analyze` clean,
  `dart test` -> 12 passed (11 + bootstrap smoke), commit `1d5bc4c` tree
- recorded: cycle 0, before any change

## Cycle 1: U1 — refreshNow returns the provider's fresh token and persists it (FR-002, FR-005)

- test: `test/auth_service_suite_test.dart::forced + failed refresh (FR-002, FR-003) U1` (new)
- red: passed on first run — brownfield additive coverage. Deliberate mutant:
  `_refresh` bypasses the provider (`final freshToken = session.token;`) —
  the stale `access-1` is returned and re-persisted, the test failed. Reverted.
- green: no implementation change required. Suite `dart test` -> 29 passed.
- refactor: none needed.
- commit: this feature's TDD commit (test+evidence co-change)

## Cycle 2: U2 — currentSession refreshes at the exact window boundary (FR-002)

- red: passed on first run. Mutant: `>=` weakened to `>` in `_needsRefresh` —
  at `now + window == expiresAt` the refresh no longer fires, the test
  failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 3: U3 — a token with expiresAt == null is never refreshed (FR-002)

- red: passed on first run. Mutant: the null-expiry escape inverted to
  `return true` — a never-expiring token was force-refreshed
  (`refreshCalls 1`), the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 4: U4 — currentSession propagates refresh_failed (FR-003)

- red: passed on first run. Mutant: `currentSession` swallows refresh errors
  and returns the stale session — no exception surfaced, the test failed.
  Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 5: U5 — refreshNow propagates refresh_failed (FR-003)

- red: passed on first run. Mutant: `refreshNow` returns the loaded session
  instead of refreshing — no exception surfaced, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 6: U6 — refresh with a missing provider raises unknown_provider (FR-003)

- red: passed on first run. Mutant: `_refresh`'s unknown-provider guard
  degraded to `notSignedIn` — the typed code no longer matched, the test
  failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 7: U7 — signOut still clears when the provider's revoke throws (FR-004)

- red: passed on first run. Mutant: the revoke's `.catchError((_) {})`
  removed — `signOut` propagated the provider's `StateError` and the
  persisted session survived, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 8: U8 — signOut with a missing provider skips the revoke but still clears (FR-004)

- red: passed on first run. Mutant: the store delete gated on
  `provider != null` — with no registered provider the session was never
  cleared, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 9: U9 — no injected store: in-memory default persists and restores (FR-005)

- red: passed on first run. Mutant: the default store collapsed to
  `sessions!` — sign-in without an injected store crashed, the test failed.
  Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 10: U10 — default stores are isolated per instance (FR-005)

- red: passed on first run. Mutant: `_InMemorySessions`' map made `static` —
  a second default-constructed service observed the first's session, the
  test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 11: U11 — re-signing in replaces the persisted session (FR-005, FR-006)

- red: passed on first run. Mutant: `_persist` keyed the stored session by
  `'$sessionKey-${session.id}'` instead of `sessionKey` — the second
  sign-in left two stored sessions and the restored payload was stale, the
  test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 12: U12 — a stored session without the authJson entry reads signed-out (FR-005)

- red: passed on first run. Mutant: the `authJson` key filter bypassed
  (`|| true`) — the unrelated storage entry was decoded as the auth payload
  and `restore` crashed, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 13: U13 — a corrupted authJson payload surfaces the decode error (FR-005)

- red: passed on first run. Mutant: `_loadRaw` swallowed decode errors and
  returned null (silent signed-out) — no `FormatException` surfaced, the
  test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 14: U14 — canonical id + displayName fallback (FR-006)

- red: passed on first run. Mutant: the displayName fallback weakened to
  `'anonymous'` — the identity no longer fell back to the subject, the test
  failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 15: U15 — refresh bumps updatedAt and keeps createdAt (FR-006)

- red: passed on first run. Mutant: `copyWith` dropped the `updatedAt`
  stamp — the refreshed session kept the stale timestamp, the test failed.
  Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 16: U16 — AuthSession round-trips toJson → fromJson (FR-007)

- red: passed on first run. Mutant (generated `auth_session.g.dart`):
  `toJson` mapped `'updatedAt': instance.createdAt` — the round-trip lost
  the timestamp, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 17: U17 — copyWith replaces only given fields; field-based equality (FR-007)

- red: passed on first run. Mutant (generated `auth_session.zorphy.dart`):
  `operator ==` dropped the `updatedAt` comparison — sessions differing only
  in `updatedAt` compared equal, the test failed. Reverted.
- green: no implementation change. Suite 29 passed.

## Cycle 18: U18 — registerAuthDependencies registers a lazy singleton (FR-008)

- red: passed on first run. Mutant: `registerLazySingleton` degraded to
  `registerFactory` — repeated resolution yielded distinct instances, the
  test failed. Reverted.
- green: no implementation change. Suite `dart test` -> 30 passed
  (12 baseline + 18 additive), `dart analyze` clean.
