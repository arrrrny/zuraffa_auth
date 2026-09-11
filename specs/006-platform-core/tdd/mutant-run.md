# Mutant Run: 006-platform-core

Deliberate-mutant sweep over the core machinery (the behavior carrier this
feature adds). Protocol: inject, observe the targeted test failing, revert
byte-for-byte, re-observe green.

| id | subject | mutant | observation | verdict |
| -- | ------- | ------ | ----------- | ------- |
| U3 | `platform_auth_envelope.dart` | `no_credentials` core-default case label typo'd out | targeted test failed (adapter type arrived instead of AuthException) | KILLED |
| U6 | `platform_auth_envelope.dart` | sentinel conversion built `channel_error` instead of `timeout` | targeted test failed (code + recoverable mismatch) | KILLED |

The adapter-side behaviors carry no new mutants: their suites are untouched
regression proof (FR-006) — every behavior in them was already mutant-proven
in specs 003/004/005.
