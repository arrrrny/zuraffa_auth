# Tasks: 007-firebase-auth-provider

Firebase adapter (app-facing core logic + `packages/zuraffa_auth_firebase`)
delivered through the repo's TDD loop. Execution order: test-first suite
(red) → implementation (green) → docs + evidence → PR.

## 1. Suite (test-first — the behaviors)

- [ ] 1.1 **[TEST]** `packages/zuraffa_auth/test/firebase_auth_provider_test.dart`:
      in-memory `FirebaseAuthGateway` fake + groups for FR-001 method
      dispatch + payload mapping, FR-002 kinds/ids, FR-003/004 credential
      stream semantics (current-on-subscribe, change, signed-out null,
      broadcast), FR-005 refresh lifecycle, FR-006 best-effort signOut,
      FR-009 restore + auto-refresh journey through AuthService/zuraffa_session.
- [ ] 1.2 **[TEST]** `packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart`:
      scripted invoke/listen seams + groups for FR-008 envelope decode, error
      taxonomy (recoverable set, `no_credentials` → `invalidCredentials`,
      verbatim unknown codes, timeout), event-stream typing, and the
      composition root (three providers over one channel).
- [ ] 1.3 Observe the honest red: the new subjects are absent, so every group
      fails for the right reason (record the red lines).

## 2. Implementation (green)

- [ ] 2.1 Port extension in `packages/zuraffa_auth`: `CredentialStreamProvider`
      + `FirebaseAuthGateway` + `FirebaseSignInMethod` + `FirebaseAuthException`
      + `FirebaseAuthProvider` (FR-001…007), exported from the barrel.
- [ ] 2.2 `packages/zuraffa_auth_firebase`: pubspec (flutter + firebase_auth +
      google_sign_in + sign_in_with_apple), `FirebaseAuthChannel` envelope +
      taxonomy (FR-008), plugin-wired gateway, composition root, barrel.
- [ ] 2.3 **[TEST]** Suite green (core `dart test -j 2`, federated
      `flutter test --concurrency=2`); `dart analyze` / `flutter analyze` clean.

## 3. Docs + evidence

- [ ] 3.1 `packages/zuraffa_auth_firebase/README.md`: channel protocol, error
      taxonomy, real-project setup (Firebase project, Google/Apple plumbing);
      root README package table + install guide line.
- [ ] 3.2 `tdd/verification.md` audit, verdict recorded.
