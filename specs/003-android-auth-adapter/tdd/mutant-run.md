# Mutant Run: 003-android-auth-adapter

Deliberate-mutant sweep over the taxonomic/mapping/contract behaviors after
the natural-red cycles. Protocol: inject one mutant into the subject, observe
the targeted test failing through the profile's single command, revert
byte-for-byte from the pre-injection copy, re-observe green.

| id | subject | mutant | observation | verdict |
| -- | ------- | ------ | ----------- | ------- |
| U2 | `android_auth_channel.dart` | `user_cancelled` case label typo'd out of the recoverable set | targeted test failed (recoverable true expected, false actual) | KILLED |
| U4 | `android_credential_auth_provider.dart` | `_invoke` context-metadata merge removed (first injection at the signIn call-site survived — see below) | targeted test failed (packageName/signatureHash absent) | KILLED |
| U8 | `android_secure_session_store.dart` | `load` corrupt-payload try/catch removed | targeted test failed (FormatException surfaced instead of signed-out) | KILLED |

Runner: perl in-place edit + /tmp pre-injection copies; suite re-verified
23/23 green after restoration.

Honest note: mutant U4's first injection (removing the signIn call-site
merge) SURVIVED and was recorded — the merge in `_invoke` still supplied the
metadata, so the mutant removed a duplicated line, not the feature. The
re-injection targeted the actual seam and was killed.
