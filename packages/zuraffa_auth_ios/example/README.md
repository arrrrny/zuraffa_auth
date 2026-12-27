# zuraffa_auth_ios example

Offline self-verifying example exercising all 7 primary symbols exported by
`package:zuraffa_auth_ios/zuraffa_auth_ios.dart` over a fake `ChannelInvoke`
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
| REQ-08 | `IosAuthChannel`, `IosAuthContext`, `IosAuthException`, `IosCredentialAuthProvider`, `IosKeychainPolicy`, `IosKeychainSessionStore`, `IosSecureCredentialProvider` | Context propagation, sign-in/refresh/sign-out, `IosKeychainPolicy` variants & unknown `invalid_policy`, null Keychain read, credential CRUD, `IosAuthException` mapping |

## Known Gaps & Workarounds

None.
