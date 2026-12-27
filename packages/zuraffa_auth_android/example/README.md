# zuraffa_auth_android example

Offline self-verifying example exercising all 6 primary symbols exported by
`package:zuraffa_auth_android/zuraffa_auth_android.dart` over a fake
`ChannelInvoke` seam.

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
| REQ-07 | `AndroidAuthChannel`, `AndroidAuthContext`, `AndroidAuthException`, `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidSecureCredentialProvider` | Context propagation, sign-in/refresh/sign-out, malformed payload typed failure, `AndroidAuthException` mapping, session & credential CRUD, `registerWith` |

## Known Gaps & Workarounds

None.
