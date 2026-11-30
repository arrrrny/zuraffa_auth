This page documents the single mechanism by which an authenticated `AuthSession` survives an application restart: the `AuthService` serializes the session to plain JSON and hands it to a `SessionPort` (from the `zuraffa_session` package) as one storage entry keyed `authJson`. The scope here is the **write path, the read path, the default-store fallback, and the shape-mismatch contract** — the seam that turns an in-memory login into a durable, cross-runtime session. Token-refresh mechanics live in [AuthService Lifecycle](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out); the platform keychain/secure-store adapters that satisfy `SessionPort` are covered per-platform in the adapter pages.

## The Persistence Seam: AuthService → SessionPort → authJson
Persistence is deliberately narrow. `AuthService` never touches a file, a keychain, or a database directly; it depends only on the abstract `SessionPort` and a single storage key. The constructor accepts an optional `sessions` store and a `sessionKey` (defaulting to `'auth'`), and falls back to a private in-memory store when none is injected. The magic string `'authJson'` is a compile-time constant, `_kAuthJson`, that names the one `StorageEntry` the service reads and writes. This means the entire persistence contract is expressible as: *serialize `AuthSession` to JSON, wrap it in a `PortableSession` carrying exactly one `authJson` entry, and `save` it under `sessionKey`*.

```mermaid
flowchart LR
    subgraph Core["zuraffa_auth (pure Dart)"]
        AS["AuthService"]
        K["_kAuthJson = 'authJson'"]
        AS --- K
    end
    subgraph Session["zuraffa_session"]
        SP["SessionPort (abstract)"]
        PS["PortableSession"]
        SE["StorageEntry(key: authJson)"]
        PS --> SE
    end
    subgraph Stores["SessionPort implementations"]
        IM["_InMemorySessions (default)"]
        FS["FileSessionStore (example)"]
        KS["Android / iOS / macOS stores"]
    end
    AS -->|"save / load / delete"| SP
    SP -.-> IM
    SP -.-> FS
    SP -.-> KS
    AS -->|"jsonEncode(session.toJson())"| SE
```

The diagram above shows the dependency direction: `AuthService` writes only to the `SessionPort` abstraction, and the concrete store — in-memory, file-based, or a platform keychain — is a swappable leaf. The `authJson` entry is the wire format that every store persists verbatim.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50)

## The Write Path: _persist and the PortableSession Envelope
Every state-changing operation — `signIn`, a successful `currentSession` refresh, and `refreshNow` — funnels through the private `_persist` method. `_persist` constructs a `PortableSession` whose `id` is the service's `sessionKey`, whose `name` is `auth:<identity.id>`, and whose `origin` is the fixed `zuraffa://auth`. The payload itself is a single `StorageEntry` with `key: 'authJson'`, `area: 'localStorage'`, and a `value` produced by `jsonEncode(session.toJson())`. Because the entry value is plain JSON text (not a platform blob), the same bytes are portable across the file store, the encrypted Android store, and both Apple keychains — the store persists an opaque string and never inspects its shape. Re-signing in simply calls `_persist` again under the same `sessionKey`, so the new envelope overwrites the old and exactly one session remains.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178)

| `PortableSession` field | Value written by `_persist` | Purpose |
| -- | -- | -- |
| `id` | `sessionKey` (default `'auth'`) | The load key; one auth session per store in v1 |
| `name` | `'auth:<identity.id>'` | Human-readable label tying the envelope to its provider |
| `origin` | `'zuraffa://auth'` | Fixed origin marker for the auth envelope |
| `cookies` | `const []` | Unused by the auth flow |
| `storage[0].key` | `'authJson'` | The single entry the read path looks up |
| `storage[0].value` | `jsonEncode(session.toJson())` | The plain-JSON serialized `AuthSession` |
| `storage[0].area` | `'localStorage'` | Storage-area hint carried through the port |

## The Read Path: _loadRaw and the authJson Lookup
`restore`, `currentSession`, `refreshNow`, and `signOut` all begin by calling the private `_loadRaw`, which is the sole reader of persisted state. It calls `sessions.load(sessionKey)`; a `null` result means "no envelope" and reads as signed out. If an envelope exists, `_loadRaw` searches its `storage` list for the entry whose `key == 'authJson'` via `firstOrNull`. A missing entry also reads as signed out (`null`). When the entry is present, its `value` is decoded with `jsonDecode` and handed to `AuthSession.fromJson`. This produces two deliberately different outcomes for a malformed store: a **missing** `authJson` entry is a clean signed-out, while a **corrupted** `authJson` value lets the `FormatException` from `jsonDecode` propagate — the store is never silently treated as signed out when the data is present but broken.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L157)

| Stored state | `_loadRaw` result | Contract rationale |
| -- | -- | -- |
| No envelope at `sessionKey` | `null` (signed out) | Nothing was ever persisted |
| Envelope without an `authJson` entry | `null` (signed out) | Shape mismatch — treat as absent |
| `authJson` value is valid JSON | `AuthSession.fromJson(...)` | Normal restore |
| `authJson` value is corrupted JSON | throws `FormatException` | Present-but-broken surfaces the decode error |

The suite pins both branches of this contract explicitly: test **U12** seeds a store whose payload lacks the `authJson` key and asserts `restore()` returns `null`, while **U13** seeds a corrupted `authJson` value and asserts the `FormatException` surfaces rather than a silent signed-out.

Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L220-L232)

## The Default Store: Per-Instance In-Memory Isolation
When no `SessionPort` is injected, the constructor supplies a private `_InMemorySessions` backed by a `Map<String, PortableSession>`. This default is **isolated per `AuthService` instance** — two services constructed without a store cannot see each other's sessions, because each gets its own map. This makes a default-constructed service a clean, signed-out-by-default sandbox suitable for tests and apps that never persist. Injecting a real store (a `FileSessionStore`, or a platform adapter's keychain store) is what upgrades the service to restart-survival; the default is deliberately ephemeral.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

Tests **U9** and **U10** lock this in: U9 confirms a default-constructed service persists to its in-memory store and restores the session, and U10 confirms a second default-constructed service reads `null` — the stores are isolated.

Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L172-L195)

## Restart Survival and the Portability Guarantee
The end-to-end promise is that a brand-new `AuthService` pointed at the *same* store restores the session without new credentials. The shipped suite simulates a restart by constructing a fresh service over the same `FileSessionStore` and asserting `restore()` returns the original identity and access token. A companion test proves the persisted entry is **plain JSON** — it decodes the `authJson` value and reads `identity.subject` and `token.accessToken` directly from the decoded map, confirming the format is portable across runtimes rather than a platform-specific blob. The runnable example wires this for real by injecting `FileSessionStore(home)`, so killing and relaunching the app brings the session back.

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L76-L103)

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L178-L194)

Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34)

## How the Platform Stores Satisfy the Same Contract
Each platform adapter implements `SessionPort` by persisting the *same* `PortableSession` JSON envelope — the `authJson` entry included — into platform-encrypted storage, and each honors the FR-009 rule that a corrupted payload reads as signed-out rather than throwing. The differences are only in the storage backend and the key namespace, summarized below. The per-platform accessibility and partition policies are detailed in the adapter pages.

| Adapter | Store class | Backend | Key namespace | Corrupt-payload behavior |
| -- | -- | -- | -- | -- |
| Android | `AndroidSecureSessionStore` | EncryptedSharedPreferences via channel | `auth-session:` prefix | reads as `null` (signed out) |
| iOS | `IosKeychainSessionStore` | Keychain via channel | `zuraffa-auth.session.` service prefix | reads as `null` (signed out) |
| macOS | `MacosKeychainSessionStore` | Data-protection Keychain via channel | `zuraffa-auth.session.` service prefix | reads as `null` (signed out) |

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L7-L38)

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L9-L54)

Sources: [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L8-L52)

Each adapter's `register…AuthDependencies` composition root binds its store as a `SessionPort` lazy singleton — the same contract the root `registerAuthDependencies` consumes — so the app-facing `AuthService` is agnostic to which store is wired.

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L41-L43)

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L43-L48)

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L45-L51)

## The FR-005 Contract in One Place
The persistence behavior documented above is codified as **FR-005** in the service spec: persistence travels through the `SessionPort` as a single `authJson` entry carrying plain JSON; re-signing in replaces the prior session; a payload lacking `authJson` reads as signed out; a corrupted payload surfaces the decode error; and a store-less service defaults to a per-instance in-memory `SessionPort`. The spec's assumptions also fix the v1 boundary — exactly one auth session under `sessionKey`, with multi-account support and typed hardening of the corrupted-payload case explicitly out of scope.

Sources: [spec.md](specs/001-auth-port/spec.md#L125-L133)

Sources: [spec.md](specs/001-auth-port/spec.md#L179-L189)

## Where to Go Next
Having traced how a session is persisted and restored, continue into the generated serialization surface with [Generated Entities (AuthToken, AuthIdentity, AuthSession) and the Zorphy Workflow](12-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow) to see how `toJson`/`fromJson` round-trip every field. For the refresh-and-restore lifecycle that reads and rewrites this entry, see [AuthService Lifecycle](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out). To see how each platform keychain actually stores the envelope, jump to [Android Adapter](15-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), or [macOS Adapter](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain).