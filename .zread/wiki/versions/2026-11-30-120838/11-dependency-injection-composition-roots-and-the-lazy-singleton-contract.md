Every package in the `zuraffa_auth` family ships exactly one wiring entry point: a free function that takes a `GetIt` and registers a small number of **lazy singletons** against the framework's own contracts. This page documents those composition roots — what they register, what they deliberately refuse to register, the ordering constraints between them, and the single behavioral guarantee (`identical(a, b) == true` on repeated resolution) that the test suite proves by mutation. The scope is the wiring layer only: the service's runtime behavior lives in [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out), and the platform channel envelopes in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing).

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [spec.md](specs/001-auth-port/spec.md#L145-L148)

## Two Composition Styles, One Contract

The family supports dependency injection twice over, and the two styles are not redundant — they serve different consumers. **Constructor injection** is the primary style: `AuthService` takes `providers`, `sessions`, `sessionKey`, and `now` directly, and every test in the core suite builds the service that way. **Container composition** is the convenience style: a `register…Dependencies` function binds the same objects onto a caller-supplied `GetIt` so an app can resolve `AuthService` from anywhere without threading it through widget constructors.

| Dimension | Constructor injection | Container composition |
| --- | --- | --- |
| Entry point | `AuthService(providers: …, sessions: …)` | `registerAuthDependencies(getIt, …)` |
| Who owns the instance | The caller, explicitly | The container, lazily on first resolution |
| Clock injection (`now`) | Available | Not exposed — the root registers the default clock |
| `sessionKey` override | Available | Not exposed — the root uses `'auth'` |
| Typical consumer | Tests, isolates, library embeds | Flutter apps, the runnable example |
| Isolation mechanism | A new object per construction | `GetIt.asNewInstance()` or `GetIt.instance..reset()` |

The asymmetry in the table is the important part: the composition root exposes a **narrower** surface than the constructor. It forwards only `providers` and `sessions`, so anything requiring a deterministic clock or a custom storage key must construct `AuthService` directly — which is precisely what the core suite does when it pins time to `1_000_000`.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L15-L23)

## The Root Composition Root

`registerAuthDependencies` is four lines of body and one registration. It registers **`AuthService` and nothing else** — providers and the session store are captured as ordinary parameters and handed to the constructor at resolution time, never looked up from the container.

```mermaid
graph TD
    APP["App code"] -->|"registerAuthDependencies(getIt, providers, sessions)"| ROOT["Root composition root"]
    ROOT -->|"registerLazySingleton"&lt;AuthService&gt;"| CTOR["AuthService(providers, sessions)"]
    CTOR --> PM["providers map<br/>keyed by provider.id"]
    CTOR --> DEF{"sessions == null?"}
    DEF -->|"yes"| MEM["_InMemorySessions<br/>(per-instance map)"]
    DEF -->|"no"| EXT["Injected SessionPort<br/>File / Keychain / Encrypted"]
    APP -->|"getIt&lt;AuthService&gt;()"| CTOR
```

This is a **service-locator-free service**: `AuthService`'s own body contains no reference to `GetIt`, so the class is fully usable in a pure-Dart process with no container at all. The container is an app-integration convenience layered above a plain constructor, not a runtime dependency of the domain. The registration itself is the normative `FR-008` of the founding spec, whose layer contract declares the signature as `register(GetIt, {Iterable<AuthProvider>}, {SessionPort}) -> void`.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [spec.md](specs/001-auth-port/spec.md#L150-L158)

## The Lazy Singleton Contract

`registerLazySingleton` carries exactly two guarantees, and the family depends on both. First, **construction is deferred**: the factory closure does not run at registration time, so registering the auth stack in `main` before `runApp` costs nothing until something actually asks for `AuthService`. Second, **resolution is memoized**: the first `getIt<AuthService>()` builds the instance, and every later resolution returns that same object.

| Contract clause | Mechanism | Observable consequence |
| --- | --- | --- |
| Deferred construction | Factory closure stored, not invoked | Registration is side-effect-free and cheap |
| Memoized resolution | Container caches the built instance | `identical(first, second)` is `true` |
| One instance per container | Cache is per-`GetIt` | `asNewInstance()` yields an isolated stack |
| No re-registration semantics | A second `register…` call replaces the factory | Test isolation is achieved by `reset()`, not by overwriting |

The single-instance clause matters more than it looks, because `AuthService` is **stateful by design**: it holds the provider map, the store, and the clock, and its `_InMemorySessions` default keeps a private `Map` that would silently fragment if two services were built over the same container. The suite asserts the contract with the smallest possible probe — resolve twice, compare identity — and the deliberate-mutant sweep proves the assertion has teeth by degrading `registerLazySingleton` to `registerFactory`, which makes the two resolutions distinct and fails the test.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L203), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L314-L325), [mutant-run.md](specs/001-auth-port/tdd/mutant-run.md#L22-L22), [cycle-log.md](specs/001-auth-port/tdd/cycle-log.md#L153-L161)

## Adapter Composition Roots: One Shape, Four Instances

Each platform package exposes a sibling function with the same silhouette: take the `GetIt`, take an optional channel plus flavor knobs, and register **the provider as `AuthProvider`** and **the store as `SessionPort`** — the two contracts the root consumes. Nothing adapter-specific leaks into the container's type namespace.

| Function | Registers | Flavor parameters | Defaults when omitted |
| --- | --- | --- | --- |
| `registerAndroidAuthDependencies` | `AuthProvider`, `SessionPort` | `channel`, `context`, `timeout` | Throwing channel; `AndroidAuthContext('unknown','unknown')` |
| `registerIosAuthDependencies` | `AuthProvider`, `SessionPort` | `channel`, `context`, `timeout`, `policy` | Throwing channel; `IosKeychainPolicy.afterFirstUnlock()` |
| `registerMacosAuthDependencies` | `AuthProvider`, `SessionPort` | `channel`, `context`, `timeout`, `dataProtection` | Throwing channel; `dataProtection = true` |
| `registerFirebaseAuthDependencies` | `List<AuthProvider>`, `FirebaseAuthProvider` ×3 by name | `gateway` | `_UnwiredFirebaseGateway` |

The channel-resolution expression is identical across the three native adapters, and it encodes a three-way decision that is easy to get wrong: a missing channel produces a stub that throws a typed `channel_not_wired`, a supplied channel with no timeout is used as-is, and a supplied channel *with* a timeout is **re-wrapped** rather than mutated, so the caller's channel object is never modified.

```mermaid
graph TD
    A["channel == null?"] -->|"yes"| T["Channel whose invoke throws<br/>typed channel_not_wired"]
    A -->|"no"| B["timeout == null?"]
    B -->|"yes"| C["Use the injected channel as-is"]
    B -->|"no"| D["Re-wrap: new Channel(invoke, timeout)"]
    T --> R["registerLazySingleton of provider + store"]
    C --> R
    D --> R
```

Because the provider and the store share the **same** `wired` channel instance, one registration decision propagates to both halves of the stack — the credential path and the persistence path always agree on transport and timeout. The adapter specs state this as their own functional requirement (`FR-009` for Android, `FR-010` for iOS and macOS), and the suites verify it end to end by registering with a 10 ms timeout over an 80 ms scripted channel and asserting a recoverable `timeout` failure on the first `signIn`.

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L11-L44), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L12-L49), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L11-L52), [spec.md](specs/003-android-auth-adapter/spec.md#L74-L77), [spec.md](specs/004-ios-auth-adapter/spec.md#L78-L82), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L220-L241)

## The Unwired Default: Fail Typed at First Use

None of the four composition roots refuses to register. Each one has a **deliberately inert default** that keeps the container complete while making every operation fail with a typed, non-recoverable error carrying the code `channel_not_wired` and a message naming the function the caller forgot to pass a dependency to. This is the same discipline as the adapters' throwing channel, expressed at a different altitude: the Firebase root substitutes a `_UnwiredFirebaseGateway` whose `call` throws and whose `events` returns `Stream.error`, both with one shared const exception.

| Root | Inert default | Failure surface | Recoverable |
| --- | --- | --- | --- |
| Android / iOS / macOS | Channel built from a throwing `invoke` | Every provider and store call | `false` |
| Firebase | `_UnwiredFirebaseGateway` | `call` throws; `events` emits an error | `false` |

The design consequence is that **registration order is not a correctness hazard** — an app may register the whole stack at startup and wire the real transport later, and the failure mode is a precise typed error rather than a null dereference or a late `StateError`. The Firebase suite asserts exactly this: register with no gateway, resolve the first provider from the list, and observe `FirebaseAuthException` with code `channel_not_wired`.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L31), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289)

## The List Seam and Named Registrations

Firebase is the one root that registers more than a pair, because a federated identity provider is really **three method instances over one gateway**. The root builds the three `FirebaseAuthProvider` objects eagerly in the function body, registers them as a single `List<AuthProvider>` lazy singleton for the root composition to consume, and additionally registers each instance by name via `instanceName: provider.id` so a storefront can subscribe to one method's credential stream.

| Registration key | Type | Purpose |
| --- | --- | --- |
| (default) | `List<AuthProvider>` | Handed wholesale to `registerAuthDependencies` |
| `firebase-anonymous` | `FirebaseAuthProvider` | Named resolution for the anonymous method |
| `firebase-google` | `FirebaseAuthProvider` | Named resolution; the stream consumer's usual target |
| `firebase-apple` | `FirebaseAuthProvider` | Named resolution for Sign in with Apple |

Identity stability across the two registration forms is guaranteed by construction: the named registrations return **the very same objects** held in the list, so `getIt<FirebaseAuthProvider>(instanceName: 'firebase-google')` is `same(...)` as `providers[1]`. That is asserted directly in the suite, alongside the ordering of ids and kinds and the capability check that every instance implements `CredentialStreamProvider`.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L41-L55), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L272)

## Composition Order and the Resolution Timeline

The two-stage wiring — adapter root first, service root second — is not stylistic. The canonical Firebase sequence passes `getIt<List<AuthProvider>>()` as an **argument**, which resolves the list at the moment `registerAuthDependencies` is called; reversing the two lines throws before the app ever renders.

```mermaid
sequenceDiagram
    participant App
    participant C as GetIt
    participant FR as Firebase root
    participant RR as Root registerAuthDependencies
    participant Svc as AuthService
    App->>FR: registerFirebaseAuthDependencies(getIt, gateway)
    FR->>C: lazy List&lt;AuthProvider&gt; + 3 named
    App->>C: getIt&lt;List&lt;AuthProvider&gt;&gt;()  (eager resolve)
    C-->>App: the three providers
    App->>RR: registerAuthDependencies(getIt, providers)
    RR->>C: registerLazySingleton&lt;AuthService&gt;
    App->>C: getIt&lt;AuthService&gt;()  (first resolution)
    C->>Svc: AuthService(providers, sessions)
    Svc-->>App: memoized instance
```

The example app shows the minimal form of the same timeline: `registerAuthDependencies` is called with a demo provider and a real `FileSessionStore` before `runApp`, and the first widget to need the service pulls it out of `GetIt.instance` in `initState`. Because the registration is lazy, the file store is not opened until that first resolution.

Sources: [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L6-L16), [README.md](packages/zuraffa_auth_firebase/README.md#L14-L33), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L118-L123)

## Verifying the Composition Seam

Each package tests its own root, and the isolation strategy differs by package for a practical reason: the core and Firebase suites share the process-wide default container and therefore call `reset()`, while the native adapter suites prefer `GetIt.asNewInstance()` so a test's registrations can never leak into a sibling test.

| Suite | Container strategy | What the test proves |
| --- | --- | --- |
| `auth_service_suite_test.dart` (U18) | `GetIt.instance..reset()` | Repeated resolution is `identical` — the lazy singleton contract |
| `android_auth_adapter_test.dart` (U9) | `GetIt.asNewInstance()` | Provider id/kind, store type, memoized provider, timeout honored |
| `ios_auth_adapter_test.dart` (U10) | `GetIt.asNewInstance()` | Same shape, plus end-to-end `timeout` over a slow scripted channel |
| `macos_auth_adapter_test.dart` (U10) | `GetIt.asNewInstance()` | Same shape for the data-protection flavor |
| `firebase_auth_channel_test.dart` | `GetIt.instance..reset()` | Three ids/kinds in order, named identity, unwired default fails typed |

The grammar itself protects this seam from drift: `registerAuthDependencies` is listed among the audited spec's required contract rows and seam names, and `lazy singleton` is one of the frozen normative topics that a grammar refit may not silently redefine.

Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L314-L325), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L421-L435), [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L416-L428), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L416-L428), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L51-L96)

## What the Container Deliberately Does Not Do

Reading the four roots side by side, the container is kept intentionally anemic. It performs **no scope management** (no per-request or per-session lifetimes), **no asynchronous initialization** (nothing awaits `Firebase.initializeApp()` on the app's behalf — the README puts that call before registration), and **no disposal** (`AuthService` holds no resource requiring a `dispose`, so there is nothing to register a callback for). It also performs **no validation**: because `AuthService` collapses the provider iterable into a map keyed by `provider.id`, two providers sharing an id silently reduce to the last one, and the container neither detects nor prevents it. Duplicate-id hygiene is therefore the caller's responsibility, which is why the Firebase root goes out of its way to derive distinct ids (`firebase-<method>`) for its three instances.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L48), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L41-L48), [README.md](packages/zuraffa_auth_firebase/README.md#L86-L92), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L46-L52)

## Where to Go Next

The composition root is the last piece of the core service story; the operations it wires are documented in [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out), and the persistence contract behind the injected `SessionPort` in [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry). To see the roots in their native habitat, continue into the platform layer with [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and then [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store); for the federated case, [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](18-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) explains what the three registered instances actually do. If you are adding a package of your own, [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe) is the direct continuation of this page.