`zuraffa_auth_macos` is the third and last platform adapter in the federated family: a **pure-Dart** package that puts a LocalAuthentication-shaped sign-in flow and a Keychain-backed session store behind the same `AuthProvider` and `SessionPort` contracts the root package already consumes. There is no native code in the repository — the embedder is a documented method/error protocol, and the single seam through which every platform interaction passes is an injected `ChannelInvoke` function. This page dissects that adapter: the identity metadata merged into every request, the macOS-specific error taxonomy expressed as a plain `Set<String>`, the declared `dataProtection` keychain flavor, and the partition scoping that binds every Keychain write to the app's bundle identifier.

Sources: [pubspec.yaml](packages/zuraffa_auth_macos/pubspec.yaml#L1-L22), [zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L1-L11), [spec.md](specs/005-macos-auth-adapter/spec.md#L13-L21)

## One Channel, Two Contracts

The adapter's shape is a deliberate hourglass. Two public subjects — `MacosCredentialAuthProvider` (an `AuthProvider`) and `MacosKeychainSessionStore` (a `SessionPort`) — both narrow down onto a single `MacosAuthChannel`, which in turn delegates all decoding, timeout enforcement, and typed-error construction to the shared `PlatformAuthEnvelope` from `zuraffa_auth_platform`. Nothing in the package talks to a platform API directly; the only outbound dependency is the function pointer the host injects.

```mermaid
graph LR
  App["App code<br/>AuthService"] -->|AuthProvider| P["MacosCredentialAuthProvider"]
  App -->|SessionPort| S["MacosKeychainSessionStore"]
  P --> C["MacosAuthChannel"]
  S --> C
  C --> E["PlatformAuthEnvelope<br/>zuraffa_auth_platform"]
  E --> X["Injected ChannelInvoke<br/>(native embedder)"]
  CTX["MacosAuthContext<br/>bundleId + teamId"] -.-> P
  CTX -.-> S
  FL["dataProtection flag<br/>default true"] -.-> P
  FL -.-> S
```

The consequence is that the macOS adapter carries almost no logic of its own: its entire native surface is seven method names and one error-code set. Everything else is inherited from the port contracts, which is precisely why the Dart half is fully testable against a scripted fake while the native half remains an implementation detail the host owns.

Sources: [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L9-L34), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L44-L56), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63)

## The Identity Envelope: `MacosAuthContext`

macOS is the only adapter whose context carries **two** identifiers. `MacosAuthContext` is a two-field value object — `bundleId` and `teamId` — and it is merged into the argument map of *every* provider request through the private `_contextArgs` getter. The bundle identifier does double duty: it identifies the calling app to the native side, and it becomes the Keychain partition owner on writes. The team identifier is the signing-team scope the embedder needs to resolve the correct Keychain access group. The constructor's default of `('unknown', 'unknown')` is not an invitation to skip the context — it is a compile-time-safe placeholder that the composition root also falls back to when the host passes nothing.

Sources: [macos_auth_context.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_context.dart#L1-L8), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L90-L94), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L24-L25)

## Local Authorization on the Port

`MacosCredentialAuthProvider` advertises `id = 'macos-authorization'` and `kind = AuthProviderKind.biometric` — the same kind the Android and iOS adapters declare, which is what lets `AuthService` treat a local-authorization prompt and a fingerprint sheet identically downstream. `signIn` spreads the credentials' `extras` directly into the `authorize` arguments, so provider-specific parameters (a required biometric policy, a fallback code) ride the same channel without any adapter-side schema. The response mapping is defensive in two specific places: a missing `subject` and a missing `accessToken` each raise a **non-recoverable** `MacosAuthException` with code `malformed_response`, and a `null` channel payload raises `empty_response`. `tokenType` defaults to `Bearer` when the platform omits it.

`refresh` forwards the full token bundle to `refreshCredential` and maps the reply into a fresh `AuthToken`. `signOut` is intentionally the only method that swallows failures: the `try`/`catch (_) {}` around `revokeCredential` guarantees the port's "never throws" contract even when the channel itself is unwired or the transport explodes.

Sources: [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L10-L73), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L96-L112)

## The Error Taxonomy as a Pure Data Set

The macOS taxonomy is not a `switch` statement — it is a `static const Set<String>` of three codes. Membership in that set is the *entire* recoverability policy; everything outside it is non-recoverable and preserved verbatim. The mapping order inside the shared envelope matters: `no_credentials` is intercepted by the core and converted to the port-level `AuthException('invalid_credentials')` *before* the macOS mapper runs, while thrown transport failures are wrapped as `channel_error` and envelope timeouts as a recoverable `timeout`.

```mermaid
flowchart TD
  A["Channel result"] --> B{"payload carries 'error'?"}
  B -- no --> C["decoded payload map"]
  B -- yes --> D{"code == no_credentials?"}
  D -- yes --> E["AuthException('invalid_credentials')"]
  D -- no --> F{"code in recoverableCodes?"}
  F -- yes --> G["MacosAuthException(recoverable: true)"]
  F -- no --> H["MacosAuthException(recoverable: false)<br/>code preserved verbatim"]
  I["Thrown transport failure"] --> J["MacosAuthException('channel_error', recoverable: false)"]
  K["Call past timeout window"] --> L["MacosAuthException('timeout', recoverable: true)"]
```

| Native code | Typed failure | Recoverable | App-level meaning |
| --- | --- | --- | --- |
| `user_cancelled` | `MacosAuthException` | yes | The user dismissed the authorization sheet — safe to re-prompt |
| `interaction_not_allowed` | `MacosAuthException` | yes | The UI is busy or backgrounded — retry when foregrounded |
| `timeout` (native or envelope) | `MacosAuthException` | yes | The prompt or call exceeded its window — retry |
| `keychain_unavailable` | `MacosAuthException` | no | Keychain Services is unusable — configuration/infrastructure fault |
| `entitlement_missing` | `MacosAuthException` | no | Signing entitlements do not grant keychain access — build-config fault |
| `no_credentials` | `AuthException('invalid_credentials')` | n/a (port-level) | No enrolled credential — re-code by the core, message preserved |
| any unknown code | `MacosAuthException` | no | Forward compatibility: never re-coded, never guessed |

This is the same "taxonomy as data" discipline the sibling adapters follow, and the spec pins each row as a functional requirement. Unknown codes are deliberately *not* normalized, so a future macOS SDK error arrives at the app with its native identity intact rather than being flattened into a generic failure.

Sources: [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L14-L18), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L36-L41), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L107), [spec.md](specs/005-macos-auth-adapter/spec.md#L39-L49)

## Timeout Policy

`MacosAuthChannel` fixes a default window of **30 seconds** and accepts an injected override. The window is enforced inside the envelope, not in the adapter, and it is scoped to a single `call` — so a slow `authorize` prompt and a slow `secureRead` each get their own budget. A call that overruns surfaces as a recoverable `timeout`, which the test suite pins both in isolation and end to end through `registerMacosAuthDependencies`, proving the knob is functional from the composition root rather than merely accepted and ignored.

Sources: [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L20-L26), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L62-L70), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L207-L236)

## Partition-Scoped Data-Protection Keychain

The store is where macOS diverges most visibly from its siblings. `MacosKeychainSessionStore` persists `PortableSession` JSON envelopes under the `zuraffa-auth.session.` service prefix, and every call carries a **declared keychain flavor**: the boolean `dataProtection` (default `true`, the modern data-protection Keychain rather than the legacy file-based one) travels in a `_flavorArgs` map on reads, writes, key enumeration, and deletes alike. Writes carry one extra field that no other adapter sends — `partitions: [context.bundleId]` — which scopes the item to the calling app's partition so the embedder can construct a partition-scoped `SecItem` query instead of a process-wide one.

```mermaid
sequenceDiagram
  participant App
  participant Svc as AuthService
  participant P as MacosCredentialAuthProvider
  participant Env as PlatformAuthEnvelope
  participant N as Native embedder
  participant St as MacosKeychainSessionStore
  App->>Svc: signIn('macos-authorization', credentials)
  Svc->>P: signIn(credentials)
  P->>Env: call('authorize', identifier + extras + bundleId/teamId/dataProtection)
  Env->>N: invoke(method, args)
  N-->>Env: token payload + subject
  Env-->>P: decoded map
  P-->>Svc: AuthResult(token, subject, displayName?, email?)
  Svc->>St: save(PortableSession)
  St->>Env: call('secureWrite', key + value + dataProtection + partitions)
  Env->>N: invoke
  N-->>St: written
  Svc-->>App: AuthSession
```

The `SessionPort` contract is honored conservatively: `load` returns `null` for a missing value *and* for a value that fails `jsonDecode`/`fromJson` — a corrupt entry reads as signed-out and never throws. `list` enumerates via `secureKeys`, filters out any key not carrying the service prefix (foreign items in the same Keychain are skipped, not deleted), and drops unreadable entries while keeping the rest. `delete` returns the platform's own `deleted` boolean rather than assuming success.

Sources: [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L14-L81), [spec.md](specs/005-macos-auth-adapter/spec.md#L63-L78), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L178)

## Channel Protocol Reference

The host's native embedder implements exactly seven methods. The table below is the complete contract; the error column applies uniformly unless noted.

| Method | Args | Result | Notes |
| --- | --- | --- | --- |
| `authorize` | `identifier`, `secret`, `extras…`, `bundleId`, `teamId`, `dataProtection` | token payload + `subject`, `displayName?`, `email?` | missing `subject`/`accessToken` → `malformed_response` |
| `refreshCredential` | token fields + context + flavor | token payload | mapped to a fresh `AuthToken` |
| `revokeCredential` | `accessToken` + context + flavor | any | every failure swallowed |
| `secureWrite` | `key`, `value` (JSON), `dataProtection`, `partitions` | any | the only partitioned call |
| `secureRead` | `key`, `dataProtection` | `{value: String?}` | non-string → signed-out |
| `secureKeys` | `prefix`, `dataProtection` | `{keys: [String]}` | non-prefixed keys filtered |
| `secureDelete` | `key`, `dataProtection` | `{deleted: bool}` | return value is the answer |

Errors arrive either as a `{'error': {'code', 'message'}}` payload or as a thrown transport failure; both become typed `MacosAuthException`s (or the port-level `invalid_credentials`), never raw exceptions.

Sources: [README.md](packages/zuraffa_auth_macos/README.md#L25-L41), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L75-L94), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L28-L78)

## Wiring: `registerMacosAuthDependencies`

The composition root registers both subjects as lazy singletons — `MacosCredentialAuthProvider` under `AuthProvider`, `MacosKeychainSessionStore` under `SessionPort` — with one shared, resolved channel instance. The channel resolution is a three-way decision worth reading closely: no injected channel produces a channel whose every call throws a non-recoverable `channel_not_wired` (a loud, typed failure instead of a `null` pointer at first sign-in); an injected channel with no timeout is used as-is; an injected channel *plus* a timeout is rebuilt with the same `invoke` and the new window. The single `flavor` local is then applied to both registrations, so the provider's requests and the store's Keychain calls can never disagree about which keychain generation is in play.

| Knob | Default | Effect |
| --- | --- | --- |
| `channel` | none → `channel_not_wired` on use | the transport seam; the only mandatory input |
| `context` | `('unknown', 'unknown')` | identity + partition metadata on every request |
| `timeout` | channel's own (30 s) | rebuilds the wired channel with the new window |
| `dataProtection` | `true` | flavor flag on every provider request and store call |

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L16-L52), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L416-L452)

## How the Adapter Is Verified Without a Device

Because the native embedder is out of scope, the test suite substitutes a `_ScriptedChannel` — a fake that records every method and argument map, replays a handler, and can inject latency. That single seam is enough to prove the whole stack: ten unit groups map one-to-one onto FR-001…FR-010, and three acceptance journeys drive the **real** root `AuthService` over the scripted channel — authorize → typed result → flavored, partitioned persist; a cancelled native flow surfacing as a typed recoverable error; and a restart in which a second service built on a fresh store restores the session from the recorded write while `authorize` reports `no_credentials`.

| Group | Requirement | What it proves |
| --- | --- | --- |
| U1–U3 | FR-001…FR-003 | envelope decode, macOS taxonomy, timeout policy |
| U4–U6 | FR-004…FR-006 | `signIn` mapping + context metadata, `refresh`, best-effort `signOut` |
| U7–U9 | FR-007…FR-009 | JSON round-trip, flavor + partition args, `SessionPort` compliance |
| U10 | FR-010 | composition root, timeout honored end to end |
| A1–A3 | SC-003 | the three acceptance journeys through the real service |

The verification record marks all 22 behaviors PROVEN with a 3/3 deliberate-mutant kill rate: dropping `interaction_not_allowed` from the recoverable set, dropping `_flavorArgs` from `save`, and dropping `dataProtection` from `_contextArgs` each failed exactly the targeted test — evidence that the flavor flag and the partition argument are load-bearing rather than decorative.

Sources: [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L17-L35), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L454-L575), [verification.md](specs/005-macos-auth-adapter/tdd/verification.md#L1-L19), [mutant-run.md](specs/005-macos-auth-adapter/tdd/mutant-run.md#L7-L14)

## What Is Uniquely macOS

The three adapters share the envelope, the taxonomy-as-data pattern, and the service prefix; they differ in exactly one dimension — how the Keychain flavor is declared.

| Dimension | macOS | iOS (for contrast) |
| --- | --- | --- |
| Flavor declaration | `dataProtection: bool` on **every** call, default `true` | `IosKeychainPolicy` value on writes (`whenUnlocked` / `afterFirstUnlock` / `always`) |
| Partition scoping | `partitions: [bundleId]` on every write | none |
| Identity metadata | `bundleId` + `teamId` merged into every request | iOS context of its own |
| Distinguishing non-recoverable codes | `keychain_unavailable`, `entitlement_missing` | iOS's own set |

The design intent recorded in the spec is explicit: the flavor must be *declared and explicit*, never inferred by the native side, so a host can flip to the legacy keychain by passing `dataProtection: false` without touching Dart call sites. The known duplication of the channel envelope across the three adapters is a declared assumption with a follow-up owning the extraction — by now the envelope has in fact landed in `zuraffa_auth_platform`, and the macOS package consumes it.

Sources: [spec.md](specs/005-macos-auth-adapter/spec.md#L68-L73), [spec.md](specs/005-macos-auth-adapter/spec.md#L117-L129), [plan.md](specs/005-macos-auth-adapter/plan.md#L14-L19), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L14-L38)

## Where to Go Next

To understand the machinery this adapter merely configures, read [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables). For the sibling implementations that make the contrast concrete, see [iOS Adapter: Apple-Authorization Provider and Keychain Accessibility Policy](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy) and [Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store). To wire the adapter into an app, follow [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract) and [Quick Start: First Sign-In, Restore, and Auto-Refresh](2-quick-start-first-sign-in-restore-and-auto-refresh); for what happens to the persisted envelope, see [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry). Finally, [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](18-adding-a-fourth-adapter-the-constructor-plus-set-recipe) generalizes this page into a repeatable procedure, and [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing) explains why the scripted channel is the family's verification backbone.