# Changelog

## 7.3.2 - 2026-10-31

Mono-version fleet alignment to 7.3.2: outbound send port lands in zuraffa_intents (shareText/shareFiles behind ShareIntentService); the whole family ships at one version.

## 7.3.0

- Initial release on the family's unified version line (spec
  `007-firebase-auth-provider`, issue #21): anonymous/Google/Apple sign-in on
  the `AuthProvider` port, the `CredentialStreamProvider` credential stream
  for vendure-style token exchange, and session restore/auto-refresh through
  the zuraffa_session stack.
