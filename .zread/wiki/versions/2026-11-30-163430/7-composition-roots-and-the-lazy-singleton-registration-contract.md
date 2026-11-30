A **composition root** is the single, well-defined place in an application where concrete implementations are assembled and handed to the code that depends only on abstractions. In the Zuraffa auth family this assembly happens through a small set of `register…Dependencies` functions that all write into a shared `GetIt` service locator, and every one of them obeys the same **lazy-singleton contract**: nothing is constructed at registration time, the first lookup builds the object once, and every later lookup returns that identical instance. This page explains what those functions are, how they fit together, and why the lazy contract makes the whole family safe to wire up before the platform is ready. It is the natural companion to [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix).
Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L11-L44)

## What a Composition Root Is — and Why This Family Has Two Tiers
Think of your app as two layers: the **business logic** (screens, view-models, the `AuthService` you call to sign in) and the **infrastructure** (a Credential Manager channel on Android, a Keychain store on iOS, a Firebase gateway). The business layer never `new`s up infrastructure directly — it asks the service locator for an `AuthProvider` or an `AuthService` and receives whatever was registered. The composition root is the one spot where you, the app author, decide *which* concrete infrastructure satisfies those requests. The Zuraffa family splits this into **two tiers** so that a package can be added or removed without touching your business code: an **adapter tier** registers the platform pieces, and a **root tier** registers the `AuthService` that consumes them. Both tiers write to the same `GetIt` instance, and both are pure functions you call from `main`.
Sources: [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L16), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L6-L16)

The diagram below shows the two tiers and the contracts that connect them. Read it top-down: your app calls two register functions; the adapter function deposits an `AuthProvider` and a `SessionPort` into `GetIt`; the root function reads those same contracts back out and deposits an `AuthService`. The arrows labelled *registers* and *consumes* are the entire contract — the root never imports an Android or Firebase class, it only knows the abstract types.

```mermaid
flowchart TD
    App["Your app — main / bootstrap"] --> Adapter["registerXxxAuthDependencies(getIt, ...)"]
    App --> Root["registerAuthDependencies(getIt, ...)"]
    Adapter -->|registers| AP["AuthProvider  (or List of AuthProvider)"]
    Adapter -->|registers| SP["SessionPort"]
    Root -->|consumes| AP
    Root -->|consumes| SP
    Root -->|registers| AS["AuthService"]
    AS --> Resolve["getIt<AuthService>()  — your business code"]
```
Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

## The Registration Surface: One Function Per Package
Every package exposes exactly one composition-root function, and each is a thin wrapper over `GetIt.registerLazySingleton`. The root package registers the `AuthService`; each adapter package registers the concrete `AuthProvider` and `SessionPort` (Firebase is the one exception, registering a *list* of providers plus each by name). The table is the complete surface — if you can name your platform, you can find its registration function here.

| Function | Package | Registers into `GetIt` | Contract(s) it satisfies |
|---|---|---|---|
| `registerAuthDependencies` | `zuraffa_auth` (root) | `AuthService` | consumes `Iterable<AuthProvider>` + `SessionPort` |
| `registerAndroidAuthDependencies` | `zuraffa_auth_android` | `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore` | `AuthProvider`, `SessionPort` |
| `registerIosAuthDependencies` | `zuraffa_auth_ios` | `IosCredentialAuthProvider`, `IosKeychainSessionStore` | `AuthProvider`, `SessionPort` |
| `registerMacosAuthDependencies` | `zuraffa_auth_macos` | `MacosCredentialAuthProvider`, `MacosKeychainSessionStore` | `AuthProvider`, `SessionPort` |
| `registerFirebaseAuthDependencies` | `zuraffa_auth_firebase` | three `FirebaseAuthProvider`s (as a `List` and by `instanceName`) | `List<AuthProvider>`, named `FirebaseAuthProvider` |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L44), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L49), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L16-L52), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33)

The way these functions are surfaced matters for discoverability: each adapter's barrel file (`zuraffa_auth_android.dart`, `zuraffa_auth_firebase.dart`, …) re-exports its `register.dart`, so importing the package is enough to bring the composition root into scope — you never import an internal `src/` path. The visual layout of a single adapter package makes the pattern obvious: the `register.dart` composition root sits beside the provider, store, and channel it wires, and the barrel file re-exports them all.
Sources: [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L1-L11), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L17-L30)

```
zuraffa_auth_android/
└── lib/
    ├── zuraffa_auth_android.dart   ← barrel: exports src/register.dart
    └── src/
        ├── register.dart           ← composition root (this page)
        ├── android_credential_auth_provider.dart
        ├── android_secure_session_store.dart
        └── android_auth_channel.dart
```
Sources: [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L5-L10), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L1-L9)

## The Lazy-Singleton Contract
The single most important idea on this page is that **registration and construction are two different moments in time**. When you call `registerLazySingleton`, you hand `GetIt` a *factory closure* — `() => AuthService(...)` — and `GetIt` stores that closure without ever running it. The object does not exist yet. Only the **first** call to `getIt<AuthService>()` runs the closure, builds the object, and caches it; every **subsequent** call returns that cached instance without re-running the closure. This is why the tests assert identity with `identical(first, second)` and `same(provider)` rather than mere equality — a lazy singleton is literally the *same object* every time.
Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L213-L215), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L314-L324)

The sequence below traces a lazy singleton across its lifetime. The key observation is the contrast between the first resolution (the closure runs, an instance is built and cached) and the second (the cache answers, the closure never runs again). Registration itself sits *before* both and triggers no construction at all.

```mermaid
sequenceDiagram
    participant App
    participant GetIt
    participant Factory as "factory closure"
    App->>GetIt: registerLazySingleton(() => build())
    Note over GetIt: closure stored — nothing built yet
    App->>GetIt: getIt<AuthService>()  (1st)
    GetIt->>Factory: invoke()
    Factory-->>GetIt: fresh instance
    GetIt-->>App: instance  (now cached)
    App->>GetIt: getIt<AuthService>()  (2nd)
    GetIt-->>App: the SAME instance  (closure not re-run)
```
Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L315-L323), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L421-L434)

Laziness is not just an optimization — it is what makes the family's **"unwired default"** safe. If you register an adapter without passing a channel or gateway, the composition root does not throw. Instead it registers a *stub* channel whose every call throws a typed `channel_not_wired` error. Because the stub lives inside the deferred closure, your app boots cleanly, and the failure surfaces only when a real sign-in is attempted — a recoverable, typed error at the point of use rather than a crash at startup. The three phases of the contract line up like this.

| Phase | What `GetIt` does | Can it throw? |
|---|---|---|
| Registration (`register…`) | Stores the factory closure; runs nothing | No — even an unwired adapter registers fine |
| First resolution (`getIt<T>()`) | Runs the closure once, caches the result | Only if the unwired stub is later *called* |
| Later resolutions | Returns the cached instance (identical) | No |
Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L31), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289)

## Wiring Order and the Shared Contracts
Because the root tier *consumes* what the adapter tier *registers*, order matters: **register the adapter first, then the root.** The root function takes an `Iterable<AuthProvider>` and a `SessionPort`, and the cleanest way to supply them is to read them straight back out of `GetIt` — `registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>())`. This only works if the adapter's registration already ran. The Firebase README shows the canonical two-line sequence: register the gateway-backed providers, then register the `AuthService` from that list.
Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L4-L15), [README.md](packages/zuraffa_auth_firebase/README.md#L15-L28)

The reason the two tiers never actually touch each other's concrete classes is that they meet only on **shared abstract contracts** — `AuthProvider` and `SessionPort`. The root's constructor folds the incoming providers into a map keyed by each provider's `id`, which is the same `id` you later pass to `signIn`. This is why the adapter's chosen provider id (`android-credential`, `ios-authorization`, `firebase-google`, …) is part of the wiring contract, not an incidental string.
Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L46-L48), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L11-L11)

| Adapter | Provider `id`(s) | `AuthProviderKind` |
|---|---|---|
| Android | `android-credential` | `biometric` |
| iOS | `ios-authorization` | `biometric` |
| macOS | `macos-authorization` | `biometric` |
| Firebase | `firebase-anonymous`, `firebase-google`, `firebase-apple` | `anonymous`, `oauth`, `oauth` |
Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L11-L28), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L11-L25), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L11-L27), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L44-L55)

Firebase is the instructive special case because one sign-in *method* is one provider instance, and all three share a single gateway. Its composition root therefore registers the three instances **twice**: once as a `List<AuthProvider>` (so the root can consume them together) and once each under an `instanceName` equal to the provider id (so business code can fetch one directly, e.g. `getIt<FirebaseAuthProvider>(instanceName: 'firebase-google')`). Both registrations are lazy singletons over the *same* pre-built instances, so the list and the named lookups return identical objects.
Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L20-L32), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L272)

```mermaid
flowchart LR
    G["FirebasePluginsGateway().channel"] --> R1["registerFirebaseAuthDependencies(getIt, gateway: ...)"]
    R1 --> L["List<AuthProvider> — 3 methods, one gateway"]
    R1 --> N["FirebaseAuthProvider by instanceName"]
    L --> R2["registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>())"]
    R2 --> S["AuthService — getIt<AuthService>()"]
```
Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L29-L32), [README.md](packages/zuraffa_auth_firebase/README.md#L15-L23)

## The Constructor-Plus-Set Recipe
Each adapter's registration function accepts optional parameters and folds them into the *wired channel* before registering — a small, uniform recipe worth recognizing. If you pass no `channel`, you get the throwing stub; if you pass a `channel` and a `timeout`, you get a new channel that wraps the original's `invoke` with a timeout; otherwise the channel is used as-is. A `context` (package/bundle identity) and a store flavor (`policy` on iOS, `dataProtection` on macOS) are applied the same way, with sensible defaults so the minimal call still works. All of this runs *inside* the lazy closure, so it too is deferred to first resolution.
Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L43), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L24-L48), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L23-L51)

| Parameter | Applies to | When omitted |
|---|---|---|
| `channel` | provider + store | a throwing `channel_not_wired` stub is registered |
| `timeout` | the wired channel | the channel is used without a timeout wrapper |
| `context` | provider (and store on macOS) | a placeholder `unknown` identity is used |
| `policy` (iOS) / `dataProtection` (macOS) | the session store | a safe default flavor is chosen |
Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L48), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L16-L51)

## How the Contract Is Verified
The lazy-singleton promise is not left to chance — it is pinned by a test in every package. The root suite resolves `AuthService` twice and asserts `identical(first, second)`; the Android, iOS, and macOS suites resolve `AuthProvider` twice and assert `same(provider)`; the Firebase suite asserts the named lookup returns the same object as the list element, and that an unwired registration fails typed only on first *use*. If a future change ever switched a registration to a transient factory, these tests would fail immediately.
Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L314-L324), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L421-L434), [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L416-L428), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L289)

The contract is also part of the spec grammar itself: `registerAuthDependencies` is a required layer-contract row and a named seam, and `lazy singleton` is a frozen normative topic that a grammar refit may never redefine. In other words, the lazy-singleton behavior you rely on here is a *specification guarantee*, not merely an implementation detail.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L50-L67), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L93-L93)

## Where to Go Next
Now that the wiring mechanism is clear, follow the catalog in this order to build intuition outward from the composition root: [Quick Start: First Sign-In, Restore, and Auto-Refresh](2-quick-start-first-sign-in-restore-and-auto-refresh) shows the runtime behavior these registrations enable; [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out) walks the one real `main` that calls `registerAuthDependencies`; and [Architecture Overview: Pure-Dart Port, Pluggable Providers, Platform Adapters](8-architecture-overview-pure-dart-port-pluggable-providers-platform-adapters) explains *why* the two tiers exist. To see the abstract contracts the roots meet on, read [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures) and [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out). For the channel-and-gateway seams that the `channel`/`gateway` parameters inject, continue to [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization).