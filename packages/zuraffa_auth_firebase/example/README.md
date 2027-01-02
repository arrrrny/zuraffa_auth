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
