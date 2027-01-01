# zuraffa_auth_macos example

Offline self-verifying example exercising all 6 primary symbols exported by
`package:zuraffa_auth_macos/zuraffa_auth_macos.dart` over a fake `ChannelInvoke`
seam.

## Run

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run
```

## Coverage

| Requirement | Public Surface | Assertions |
| ----------- | -------------- | ---------- |
| REQ-09 | `MacosAuthChannel`, `MacosAuthContext`, `MacosAuthException`, `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosSecureCredentialProvider` | Context & `dataProtection` propagation, partition-scoped writes & isolation, sign-in/refresh/sign-out, credential CRUD, `MacosAuthException` mapping |

## Known Gaps & Workarounds

None.
