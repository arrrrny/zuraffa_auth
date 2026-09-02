# Deliberate-mutant red evidence (spec 001-auth-port)

| behavior | mutant | baseline | mutant | revert | verdict |
| --- | --- | --- | --- | --- | --- |
| U1 | `_refresh` bypasses the provider — returns the stale token | baseline PASS | mutant KILLED | revert PASS | OK |
| U2 | `_needsRefresh` boundary weakened (`>=` → `>`) | baseline PASS | mutant KILLED | revert PASS | OK |
| U3 | null-expiry escape inverted (never-expiring tokens force-refresh) | baseline PASS | mutant KILLED | revert PASS | OK |
| U4 | `currentSession` swallows refresh errors, returns the stale session | baseline PASS | mutant KILLED | revert PASS | OK |
| U5 | `refreshNow` returns the loaded session without refreshing | baseline PASS | mutant KILLED | revert PASS | OK |
| U6 | unknown-provider guard degraded to `notSignedIn` | baseline PASS | mutant KILLED | revert PASS | OK |
| U7 | revoke's `.catchError((_) {})` removed — signOut propagates provider failures | baseline PASS | mutant KILLED | revert PASS | OK |
| U8 | store delete gated on the provider being registered | baseline PASS | mutant KILLED | revert PASS | OK |
| U9 | default store collapsed to `sessions!` — no-store sign-in crashes | baseline PASS | mutant KILLED | revert PASS | OK |
| U10 | `_InMemorySessions` map made `static` — default stores leak across instances | baseline PASS | mutant KILLED | revert PASS | OK |
| U11 | `_persist` keys the stored session by `sessionKey + session.id` — sign-ins accumulate | baseline PASS | mutant KILLED | revert PASS | OK |
| U12 | `authJson` key filter bypassed — any storage entry decoded as the auth payload | baseline PASS | mutant KILLED | revert PASS | OK |
| U13 | `_loadRaw` swallows decode errors — corrupted payloads read as silent signed-out | baseline PASS | mutant KILLED | revert PASS | OK |
| U14 | displayName fallback weakened to `'anonymous'` | baseline PASS | mutant KILLED | revert PASS | OK |
| U15 | refresh's `copyWith` drops the `updatedAt` stamp | baseline PASS | mutant KILLED | revert PASS | OK |
| U16 | generated `toJson` maps `'updatedAt': instance.createdAt` — round-trip loses the timestamp | baseline PASS | mutant KILLED | revert PASS | OK |
| U17 | generated `operator ==` drops the `updatedAt` comparison | baseline PASS | mutant KILLED | revert PASS | OK |
| U18 | composition root degraded from `registerLazySingleton` to `registerFactory` | baseline PASS | mutant KILLED | revert PASS | OK |

Matrix: **18/18 KILLED, 0 SURVIVED.** Runner:
`scripts/mutant_matrix_auth.py` (agent workspace; protocol: per-behavior
targeted run via the profile's single command —
`dart test test/auth_service_suite_test.dart --plain-name "<id>:"` —
baseline must PASS on the clean tree, the injected mutant must FAIL, and the
subject is restored via `git checkout --` with byte-for-byte verification).
