# zuraffa_auth_firebase example

Offline self-verifying Flutter example exercising `FirebaseAuthChannel`,
`FirebasePluginsGateway`, and all 5 re-exported symbols from `zuraffa_auth`
without calling `Firebase.initializeApp()`.

## Run

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart
```

## Coverage

| Requirement | Public Surface | Assertions |
| ----------- | -------------- | ---------- |
| REQ-10 | `FirebaseAuthChannel`, `FirebasePluginsGateway`, `CredentialStreamProvider`, `FirebaseAuthGateway`, `FirebaseAuthProvider`, `FirebaseAuthException`, `FirebaseSignInMethod` | Re-export identity parity, `protocolCode` offline mapping, channel invoke/events/errors/`registerWith`, widget flow for anonymous/Google/Apple sign-in |

## Known Gaps & Workarounds

- **[arrrrny/zuraffa_auth#65](https://github.com/arrrrny/zuraffa_auth/issues/65)** —
  `zuraffa_auth` endorses `default_package: zuraffa_auth_android/ios/macos`,
  which are not Flutter plugin packages; Flutter prints endorsement warnings
  when resolving `zuraffa_auth`. Tests run cleanly offline.
