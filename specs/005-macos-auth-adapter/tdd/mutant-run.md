# Mutant Run: 005-macos-auth-adapter

Deliberate-mutant sweep. Protocol: inject one mutant into the subject,
observe the targeted test failing through the profile's single command,
revert byte-for-byte from the pre-injection copy, re-observe green.

| id | subject | mutant | observation | verdict |
| -- | ------- | ------ | ----------- | ------- |
| U2 | `macos_auth_channel.dart` | `interaction_not_allowed` case label typo'd out of the recoverable set | targeted test failed (recoverable true expected, false actual) | KILLED |
| U8 | `macos_keychain_session_store.dart` | `_flavorArgs` dropped from the `save` call args | targeted test failed (dataProtection absent from logged args) | KILLED |
| U4 | `macos_credential_auth_provider.dart` | `dataProtection` dropped from `_contextArgs` | targeted test failed (flag absent from logged args) | KILLED |

Runner: perl in-place edit + /tmp pre-injection copies; suite re-verified
26/26 green after restoration.
