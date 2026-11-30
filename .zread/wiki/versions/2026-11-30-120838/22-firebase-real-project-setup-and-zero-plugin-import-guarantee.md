This page closes the Firebase integration section by answering two operational questions that the architectural pages leave open: **what you must configure in a real Firebase project before the adapter works**, and **why the consuming app never imports `firebase_auth`, `google_sign_in`, or `sign_in_with_apple` directly**. The guarantee is not a convention — it is a structural property enforced by a single-file boundary, and this page documents both the boundary and the setup checklist that feeds it.

## The Guarantee: One File Owns Every Plugin

The federated package declares three plugins as ordinary dependencies, so a naive reading suggests the app inherits them. It does not. The package's own barrel re-exports only the *port-side* symbols and its own channel/gateway/registration code — the plugin packages are never re-exported, so an app that imports `package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart` sees no Firebase type at all.

| Symbol | Origin | Crosses the app boundary? |
| --- | --- | --- |
| `FirebaseAuthProvider`, `FirebaseAuthGateway`, `FirebaseSignInMethod`, `FirebaseAuthException`, `CredentialStreamProvider` | `zuraffa_auth` (pure Dart core) | Yes — the port surface |
| `FirebaseAuthChannel`, `FirebasePluginsGateway`, `registerFirebaseAuthDependencies` | `zuraffa_auth_firebase` | Yes — wiring surface |
| `firebase_auth`, `google_sign_in`, `sign_in_with_apple` types | the three plugins | **No — implementation detail** |

The enforcement point is `firebase_plugins_gateway.dart`, whose header states the invariant literally: it is *the only place in the family that touches* the three plugins. Every plugin symbol is imported under a private alias or confined to that file, and the gateway translates plugin calls into the neutral `{uid, idToken, …}` payload map that the port already speaks. Plugin API drift is therefore contained to one file — the spec's stated mitigation for `google_sign_in` 7.x and `sign_in_with_apple` 8.x churn.

Sources: [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L20), [pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L10-L20), [spec.md](specs/007-firebase-auth-provider/spec.md#L140-L148)

## Architecture: How a Plugin Call Reaches the Port

The data flow has three tiers. The **app** touches only the port; the **channel** wraps the raw gateway in the shared envelope and taxonomy; the **plugins gateway** is the sole plugin-aware tier. The composition root wires the three method instances (`firebase-anonymous`, `firebase-google`, `firebase-apple`) over one shared gateway, so a single `Firebase.initializeApp()` and one gateway serve all three sign-in methods.

```mermaid
flowchart TD
    App["Consuming app<br/>(zero plugin imports)"] -->|signIn / restore / refresh| Provider["FirebaseAuthProvider<br/>(pure Dart core)"]
    Provider -->|call / events| Channel["FirebaseAuthChannel<br/>envelope + taxonomy"]
    Channel -->|invoke / listen| Gateway["FirebasePluginsGateway<br/>THE ONLY plugin-aware file"]
    Gateway -->|firebase_auth| FB["Firebase Auth"]
    Gateway -->|google_sign_in| GS["Google Sign-In"]
    Gateway -->|sign_in_with_apple| SIWA["Sign in with Apple"]
    Reg["registerFirebaseAuthDependencies"] -.->|builds 3 providers over 1 gateway| Provider
    Reg -.->|accepts| Channel
```

The registration function makes the "unwired" state safe: if you register before injecting a gateway, every provider fails with a typed `channel_not_wired` error rather than a null crash — mirroring the sibling adapters' contract. The test suite asserts both the happy path (three instances, correct kinds, shared gateway identity) and the unwired failure.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L54), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L39), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L48), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L290)

## Real-Project Setup Checklist

Before any registration call, the host app must satisfy four Firebase-console and platform prerequisites. The ordering matters: `Firebase.initializeApp()` must complete before the gateway is constructed, because `FirebasePluginsGateway` reads `FirebaseAuth.instance` and `GoogleSignIn.instance` at construction time.

| Step | Platform scope | Action | Failure if skipped |
| --- | --- | --- | --- |
| 1. Project + config | All | Add a Firebase project; drop `google-services.json` (Android) / `GoogleService-Info.plist` (iOS/macOS) per `firebase_core` guides; `await Firebase.initializeApp()` before registering | Gateway construction / first call fails typed as `channel_error` |
| 2. Google | Android/iOS/macOS/Web | Configure SHA-1/SHA-256 release fingerprints and the reversed client-id URL scheme; `google_sign_in` 7.x needs **no** init call | `signInWithGoogle` surfaces a provider error |
| 3. Apple | iOS/macOS | Enable "Sign in with Apple" for the app id and add the entitlement; the gateway generates the nonce, hashes it, hands Firebase the raw nonce | `signInWithApple` surfaces a provider error |
| 4. Anonymous | All | Enable Anonymous in Firebase console (Authentication → Sign-in method) | `signInAnonymously` surfaces a provider error |

The gateway's Apple flow is worth noting because it is the one place the setup is non-obvious: `_signInWithApple` generates a cryptographically secure raw nonce, passes its SHA-256 hash to Apple, and hands Firebase the *raw* nonce alongside the identity token — the standard mitigation against credential replay. Google's flow reads the id token from `GoogleSignIn.instance.authenticate()` and requires no separate initialization in 7.x.

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L85-L104), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L25-L32), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L111-L127), [README.md](README.md#L50-L57)

## Wiring It Together After Setup

Once the checklist is satisfied, three lines connect the adapter to the rest of the family. The gateway's `.channel` getter is the recommended registration argument because it threads the plugin seams through the envelope and taxonomy in one step; the root `registerAuthDependencies` then picks up the three providers as a `List<AuthProvider>`, and `AuthService`'s restore and auto-refresh work unchanged with persistence running through `zuraffa_session`.

```dart
// after Firebase.initializeApp():
registerFirebaseAuthDependencies(
  getIt,
  gateway: FirebasePluginsGateway().channel,
);
registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>());

final auth = getIt<AuthService>();
await auth.signIn(
  'firebase-google',
  const AuthCredentials(identifier: '', secret: ''),
);
final session = await auth.restore(); // relaunch resolves the same identity
```

The three instances register together and each is also retrievable by name (`instanceName: 'firebase-google'`), which is how a token-exchange consumer locates the provider whose `credentialStream` it subscribes to. The unwired default guarantees that a misordered setup — registering before `Firebase.initializeApp()` — degrades to a typed failure rather than a crash.

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L15-L40), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L4-L33), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L6-L16)

## Troubleshooting the Boundary and the Setup

Because failures are typed at the channel, the two classes of problem — misconfiguration and miswiring — surface with distinct codes, which makes diagnosis mechanical rather than speculative.

| Symptom | Typed code | Root cause | Fix |
| --- | --- | --- | --- |
| Every call fails immediately | `channel_not_wired` (non-recoverable) | Registered without a `gateway:` argument | Pass `FirebasePluginsGateway().channel` after init |
| First call fails, gateway constructed too early | `channel_error` (non-recoverable) | `Firebase.initializeApp()` not awaited | Await init before constructing the gateway |
| Google/Apple sign-in rejected | provider code, preserved verbatim | Missing fingerprints / URL scheme / entitlement | Complete checklist steps 2–3 |
| Anonymous sign-in rejected | provider code, preserved verbatim | Anonymous provider disabled in console | Enable it (step 4) |
| Cancel / offline / rate-limit | `user_cancelled` / `network_request_failed` / `too_many_requests` (recoverable) | Expected transient conditions | Retry — the taxonomy marks these recoverable |

The taxonomy is a pure data set on the channel (`recoverableCodes`), and `no_credentials` maps to the port's `invalid_credentials` before the taxonomy is consulted. Unknown and provider-specific codes are preserved verbatim as non-recoverable — never a raw plugin exception crosses the boundary, which is the runtime counterpart of the zero-import guarantee.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L11-L18), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L83-L101), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L37-L54), [README.md](packages/zuraffa_auth_firebase/README.md#L76-L83)

## Where to Go Next

You have now traced the full Firebase path from port to plugin. To see the request/response and credential-change contract that the gateway implements, read [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events). For the nonce generation and protocol-code normalization that this page referenced, continue to [Plugin-Wired Gateway: Nonce Generation and Protocol Code Normalization](20-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization). To understand what the storefront does with the identity token exposed here, read [CredentialStreamProvider and the Storefront Token-Exchange Flow](21-credentialstreamprovider-and-the-storefront-token-exchange-flow). Then step back to the governance layer with [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar).