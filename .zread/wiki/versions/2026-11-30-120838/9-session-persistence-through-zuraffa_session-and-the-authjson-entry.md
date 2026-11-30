`zuraffa_auth` persists exactly one thing: a **single `PortableSession` envelope, written under the `sessionKey`, carrying one `StorageEntry` named `authJson` whose value is the plain-JSON encoding of an `AuthSession`**. Everything about restart survival, corruption handling, and platform portability follows from that two-layer shape — an outer transport-agnostic envelope defined by `zuraffa_session`, and an inner auth payload defined by this package. This page dissects both layers, the read/write paths that cross them, the divergent corruption contracts at each layer, and how each platform store realizes the same envelope over different encrypted backing.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L32-L50), [spec.md](specs/001-auth-port/spec.md#L125-L133)

## The Two-Layer Envelope

The persistence design is a deliberate nesting: `zuraffa_session` owns a **portable, relocatable session container** (id, name, origin, timestamps, cookies, storage entries) and knows nothing about authentication; `zuraffa_auth` owns the **meaning of one storage entry** inside that container. The service therefore never invents its own file format, keychain schema, or serialization contract — it fills one slot in a container someone else defines.

```mermaid
graph TD
    AS["AuthService"] -->|"save / load / delete by sessionKey"| SP["SessionPort<br/>(zuraffa_session)"]
    SP --> PS["PortableSession<br/>id='auth' · name='auth:&lt;providerId&gt;'<br/>origin='zuraffa://auth' · cookies=[]"]
    PS --> SE["StorageEntry<br/>key='authJson'<br/>area='localStorage'"]
    SE --> JSON["AuthSession JSON<br/>id · identity · token<br/>createdAt · updatedAt"]
    JSON --> ID["AuthIdentity<br/>id, provider, displayName, email, subject"]
    JSON --> TK["AuthToken<br/>accessToken, refreshToken?, tokenType,<br/>expiresAt?, scope?"]
```

The outer layer is assembled in `_persist` and disassembled in `_loadRaw`, and those two methods are the *only* places in the package that know the envelope exists. The inner constant is a private static, `_kAuthJson = 'authJson'`, so the entry name is not part of the public API surface and cannot drift from the reader.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L38-L38), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L178), [auth_session.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_session/auth_session.dart#L1-L20)

## The SessionPort Contract Being Consumed

`SessionPort` is a four-method, technology-agnostic contract: `save(PortableSession)`, `load(String id) -> PortableSession?`, `list()`, and `delete(String id) -> bool`. Two of its documented guarantees matter enormously to the auth layer. First, `save` **overwrites any session with the same id**, which is what makes re-sign-in replacement free of delete-then-write choreography. Second, `load` reports a corrupt or unreadable session as `null` rather than throwing — the port absorbs transport-level failure so callers see a clean "absent" signal.

| Method | Contract guarantee | What `AuthService` does with it |
| --- | --- | --- |
| `save` | Atomic, overwrites same-id session | Called on sign-in, lazy refresh, and forced refresh |
| `load` | `null` when absent **or** unreadable | Called by `restore`, `currentSession`, `refreshNow`, `signOut` |
| `list` | Skips corrupt entries, keeps the rest | Not used by the service; used by tests to assert single-session invariant |
| `delete` | Returns whether a session was removed | Called by `signOut`, return value ignored |

Because `zuraffa_auth` programs only against this port, the same compiled service runs over a file store, an encrypted-preferences store, or a keychain store without a single conditional. The spec is explicit that `FileSessionStore` internals remain `zuraffa_session`'s own contract and are exercised here only through the port.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L70-L99), [spec.md](specs/001-auth-port/spec.md#L183-L184)

## Anatomy of the authJson Payload

The entry value is `jsonEncode(session.toJson())` — no envelope, no version tag, no base64. The generated `AuthSession` codec emits five top-level keys, with `identity` and `token` as nested objects produced by their own generated codecs.

| Key | Type | Source field | Notes |
| --- | --- | --- | --- |
| `id` | `String` | `AuthSession.id` | Canonical `auth-<providerId>-<subject>` |
| `identity` | object | `AuthIdentity` | `id`, `provider`, `displayName`, `email?`, `subject` |
| `token` | object | `AuthToken` | `accessToken`, `refreshToken?`, `tokenType`, `expiresAt?`, `scope?` |
| `createdAt` | `int` | epoch ms | Stamped from the injectable clock |
| `updatedAt` | `int` | epoch ms | Re-stamped on every refresh |

The portability claim is verified directly by the shipped suite, which decodes the stored entry and asserts on `decoded['identity']['subject']` and `decoded['token']['accessToken']` — proof that the persisted artifact is readable as plain JSON by any runtime, not just by Dart.

Sources: [auth_session.g.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_session/auth_session.g.dart#L11-L38), [auth_token.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.dart#L11-L18), [auth_identity.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_identity/auth_identity.dart#L11-L18), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L178-L194)

## The Write Path: One Slot, Overwritten In Place

`_persist` builds a brand-new `PortableSession` on every call with `id: sessionKey`. It carries the auth-relevant metadata (`name: 'auth:<providerId>'`, `origin: 'zuraffa://auth'`, the session's own timestamps) and an **empty `cookies` list** — cookie persistence is out of scope for this package. The single storage entry uses `area: 'localStorage'` and the same `zuraffa://auth` origin, keeping the entry self-describing inside the envelope.

```mermaid
sequenceDiagram
    participant Svc as AuthService
    participant Port as SessionPort
    participant Back as Backing store
    Svc->>Svc: _persist(session)
    Svc->>Svc: build PortableSession(id: sessionKey)
    Svc->>Port: save(envelope)
    Port->>Back: atomic write (overwrite same id)
    Note over Port,Back: exactly one session exists afterwards
```

Three call sites reach `_persist`: `signIn` (after the provider succeeds, so failed sign-ins persist nothing), `currentSession` when the lazy refresh window fires, and `refreshNow`. All three overwrite rather than accumulate, which is why the suite can sign in twice with different subjects and still assert `store.list()` has length one with the newest subject inside the `authJson` entry.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L68), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L90-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L197-L218)

## The Read Path and Its Three Outcomes

`_loadRaw` is the single read primitive: load the envelope by `sessionKey`, scan `storage` for the entry whose `key == _kAuthJson` via `firstOrNull`, then `jsonDecode` its value into `AuthSession.fromJson`. Every public read (`restore`, `currentSession`, `refreshNow`, `signOut`) funnels through it, so the outcome table below is exhaustive for the whole package.

| Stored state | `_loadRaw` result | Rationale |
| --- | --- | --- |
| No envelope at `sessionKey` | `null` (signed out) | Port returns `null` for absent id |
| Envelope present, no `authJson` entry | `null` (signed out) | Shape mismatch treated as absence |
| `authJson` value is malformed JSON | **throws `FormatException`** | Corruption must not be silently read as logout |
| `authJson` value decodes cleanly | `AuthSession` | Normal path |

That middle pair is the subtle part. A *missing* entry is absence; a *corrupt* entry is an error. Both branches are pinned by tests that hand-seed the store with a wrong-key entry (`notAuth`) and with the literal payload `'{"broken"'`, asserting `isNull` in the first case and `throwsA(isA<FormatException>())` in the second.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L86), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L157), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L220-L232), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L354-L388)

## Two Corruption Contracts, One Layer Apart

This is the single most important nuance on the page: **corruption is handled in opposite ways at the two layers**, and both behaviors are intentional and specified.

| Layer | Corrupt input | Behavior | Where specified |
| --- | --- | --- | --- |
| `SessionPort` implementation | The whole stored envelope is unparseable | `load` → `null`, never throws; `list` skips and keeps the rest | Adapter FR-008 / FR-009 |
| `AuthService._loadRaw` | The envelope parsed but the `authJson` value is bad | `FormatException` propagates to the caller | Core FR-005 |

The reasoning is asymmetric on purpose. A platform store that cannot parse its own container has no basis to claim a session exists, so absence is the only safe answer. The service, by contrast, *did* find a session record that claims to be authenticated but cannot be understood — reporting that as a clean logout would hide data loss, so the raw decode error surfaces instead. The core spec flags hardening this into a typed error as out of scope for v1.

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L27-L38), [spec.md](specs/003-android-auth-adapter/spec.md#L69-L73), [spec.md](specs/001-auth-port/spec.md#L125-L133), [spec.md](specs/001-auth-port/spec.md#L187-L190)

## Realizing the Same Envelope on Each Platform

Every adapter store implements `SessionPort` by JSON-encoding the *same* `PortableSession` and pushing it through an injected channel with `secureWrite` / `secureRead` / `secureKeys` / `secureDelete`. What differs is the key namespace, the extra security arguments, and the backing technology.

| Store | Key / service prefix | Effective key for the auth session | Extra args per call | Backing |
| --- | --- | --- | --- | --- |
| `AndroidSecureSessionStore` | `auth-session:` | `auth-session:auth` | none | EncryptedSharedPreferences-shaped |
| `IosKeychainSessionStore` | `zuraffa-auth.session.` | `zuraffa-auth.session.auth` | `accessibility` (write) | Keychain, declared accessibility policy |
| `MacosKeychainSessionStore` | `zuraffa-auth.session.` | `zuraffa-auth.session.auth` | `dataProtection`, `partitions` (write) | Data-protection Keychain, bundleId-scoped |
| `FileSessionStore` (from `zuraffa_session`) | filesystem | `<storeDir>/sessions/auth.json` | n/a | Plain file, atomic rename |

Note that the prefix is applied to `session.id`, and `session.id` is the service's `sessionKey` — so the default keychain service is literally `zuraffa-auth.session.auth`. The iOS store additionally validates its declared policy before the first write, raising a non-recoverable `invalid_policy` rather than coercing an unknown value; the macOS store instead travels the `dataProtection` flavor on *every* call and scopes writes to the context's `bundleId`.

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L11-L24), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L14-L38), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L78-L89), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L27-L35), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L80-L81)

## Wiring: the Store Is Just Another Lazy Singleton

The store never appears in `AuthService`'s constructor call sites as a concrete type — adapters register it as `SessionPort` on `GetIt`, and the root `registerAuthDependencies` accepts an optional `SessionPort` that it forwards. When no store is injected, the service constructs a private `_InMemorySessions` inline in its initializer list, which means **each default-constructed service gets an isolated store** and a second instance cannot see the first one's session. That is a testability feature, not a persistence mode: an app that wants restart survival must inject a real store, exactly as the example does with `FileSessionStore(home)`.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L203), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L41-L43), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34)

## Verifying the Persistence Seam

Two test layers cover this seam from opposite ends. The core suite uses a seedable in-memory `SessionPort` to assert envelope contents (`authJson` present, replaced on re-sign-in, absent → signed out, corrupt → throws) and to prove default-store isolation. The adapter suites use a scripted channel to assert the key prefix and security arguments on the wire, `SessionPort` contract compliance, and a full restart journey in which a brand-new `AuthService` over the same store restores the session while the credential provider now refuses to re-authenticate.

| Test layer | Double | What it proves |
| --- | --- | --- |
| Core (`auth_service_suite_test.dart`) | `MemorySessions` / `_InMemorySessions` | Envelope shape, replacement, three read outcomes, isolation |
| Core (`auth_test.dart`) | Real `FileSessionStore` | End-to-end persistence and JSON portability |
| Adapter (`*_auth_adapter_test.dart`) | Scripted channel | Key prefix, policy/flavor args, contract compliance, restart survival |

Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L172-L233), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L440-L458), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L15-L23), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L368-L419), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L489-L537), [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L302-L327)

## Where to Go Next

The envelope is only half the story — the operations that read and write it are covered in [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out), and the generated codecs that make the `authJson` payload possible are dissected in [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow). For how the store is bound alongside providers on `GetIt`, continue to [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract). The per-platform keychain and encrypted-storage details live in [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain). To see the whole persistence loop running, see [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](6-the-runnable-example-app-sign-in-restore-refresh-sign-out).