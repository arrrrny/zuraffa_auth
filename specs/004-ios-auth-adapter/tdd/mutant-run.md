# Mutant Run: 004-ios-auth-adapter

Deliberate-mutant sweep. Protocol: inject one mutant into the subject,
observe the targeted test failing through the profile's single command,
revert byte-for-byte from the pre-injection copy, re-observe green.

| id | subject | mutant | observation | verdict |
| -- | ------- | ------ | ----------- | ------- |
| U2 | `ios_auth_channel.dart` | `biometry_lockout` case label typo'd out of the recoverable set | targeted test failed (recoverable true expected, false actual) | KILLED |
| U4 | `ios_credential_auth_provider.dart` | `_invoke` context-metadata merge removed (injected at the seam — the 003 lesson) | targeted test failed (bundleId/teamId absent) | KILLED |
| U8 | `ios_keychain_session_store.dart` | `_requireKnownPolicy()` removed from `save` | targeted test failed (invalid_policy not raised) | KILLED |

Runner: perl in-place edit + /tmp pre-injection copies; suite re-verified
25/25 green after restoration.
