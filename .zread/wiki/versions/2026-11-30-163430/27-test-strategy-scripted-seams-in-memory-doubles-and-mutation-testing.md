This page explains **how the Zuraffa auth fleet proves its tests actually bite** — not merely that they pass. The strategy rests on three pillars working in concert: **scripted seams** that stand in for native transports without a device, **in-memory doubles** that make every test hermetic and deterministic, and **mutation testing** that mechanically verifies a bug would have been caught. It is written for developers who already understand the port/adapter architecture and now want to know *why the suite is trustworthy* and *how to extend it* when adding a provider or adapter.

## The Shape of the Problem: Why Seams, Not Mocks

The fleet's packages are pure Dart over a federated plugin surface, and the CI matrix runs every member on a single `ubuntu-latest` lane precisely because nothing in `lib/` or `test/` is platform-conditional — `dart:io` appears only for files and paths, never `Platform.is*` branches. That constraint forces a testing philosophy: **the native embedder is never present, so the boundary to it must be a constructor-injected function that a test can script**. Every channel type in the family takes an `invoke` callback (and, where events exist, a `listen` callback) rather than reaching for a global plugin singleton, which means the test supplies the transport's behavior as data — canned responses, injected errors, and latencies — while the production composition root supplies the real plugin-wired implementation.

```mermaid
flowchart LR
    subgraph Test["Test process (pure Dart, no device)"]
        T[Test body] --> P[Provider / Store / Envelope]
        P --> S[Scripted seam<br/>invoke / listen / handler]
        S --> R[Scripted scenario<br/>responses · errors · latency]
    end
    subgraph Prod["Production (composition root)"]
        P2[Provider / Store / Envelope] --> G[Plugin-wired gateway<br/>real MethodChannel]
    end
    S -. "same constructor contract" .-> G
```

The seam is the *same constructor contract* in both worlds; only the injected function differs. This is why the tests exercise the **real public API** end to end — the real `AuthService`, the real channel envelope, the real composition root — with a double at exactly one boundary, the transport. The verification record for the core feature states this explicitly: providers are "exercised through deterministic scripted fakes, persistence through `SessionPort`," and "no platform channel is involved."

Sources: [test.yml](.github/workflows/test.yml#L1-L12), [verification.md](specs/001-auth-port/tdd/verification.md#L17-L18)

## Scripted Seams: The Fake Transport Contract

The scripted seam is the fleet's single most repeated test device, and it appears in near-identical shape across every adapter package. The **android**, **ios**, and **macOS** suites each define a private `_ScriptedChannel` that records every `method` name and `args` map, optionally injects a `latency`, and delegates the return value to a caller-supplied `handler`. The **firebase channel** suite splits the same idea into `_ScriptedInvoke` (request/response, with a `hang` set for timeout tests) and `_ScriptedListen` (a broadcast `StreamController` for the credential-change stream). The **firebase provider** suite goes one level higher with `FakeFirebaseGateway`, which implements the `FirebaseAuthGateway` port directly and adds a `replayCurrentFirst` flag to model the real plugin's current-user-on-listen emission.

| Double | Package | Seam it replaces | Distinctive capability |
| --- | --- | --- | --- |
| `_ScriptedChannel` | android / ios / macos | native `invoke` transport | records `calls` + `argsLog`, injects `latency` |
| `_ScriptedInvoke` + `_ScriptedListen` | firebase (channel) | plugin request/response + event stream | `hang` set forces a never-completing future for timeout |
| `FakeFirebaseGateway` | firebase (provider) | `FirebaseAuthGateway` port | `responses`/`errors` maps, `emit`/`emitError`, `replayCurrentFirst` |
| `PlatformAuthEnvelope(invoke:)` | platform core | the envelope's transport | caller's own exception factory + taxonomy mapper injected |

The `_ScriptedChannel` body is deliberately minimal — append to `calls`, append to `argsLog`, sleep if a latency is set, then run the handler — which keeps the double from becoming a **doubled subject** (a test smell the rubric flags as `HIGH`). Because the double records the exact method names and argument maps, tests assert *interaction* facts the requirement cares about (for example, that a sign-in carried the `identifier`, `packageName`, and `signatureHash`) without reaching into private state.

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L17-L34), [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L18-L36), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L17-L35), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L293-L324), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L414-L468)

The platform-core envelope test shows the same philosophy at the shared-machinery level: it defines a `_FakeAdapterException` and an `_androidMapper` taxonomy function, then feeds `PlatformAuthEnvelope` an `invoke` handler that returns success maps, error payloads, thrown `StateError`s, or non-map values on demand. This proves the envelope **always constructs the caller's own exception type** and **preserves unknown native codes verbatim as non-recoverable** — the two invariants every adapter inherits.

Sources: [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L8-L40), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L61-L92)

## In-Memory Doubles and the Determinism Toolkit

Where the scripted seam fakes the *transport*, the in-memory doubles fake the *collaborators* — the `AuthProvider` port and the `SessionPort` port — and a small determinism toolkit keeps every test reproducible. The core suite defines `FakePasswordProvider` (a deterministic password provider that counts `refreshCalls` and records `revokeCalls`) and the additive suite defines a richer `FakeAuthProvider` whose `signedIn` result, `refreshedToken`, `refreshError`, and `revokeThrows` fields are mutated per test to script success, boundary, and failure paths. Persistence is doubled by `MemorySessions` (a plain `Map<String, PortableSession>`) and by `_SharedSessions` in the firebase suite, while the shipped baseline suite uses the *real* `FileSessionStore` against a fresh temp directory per run.

Determinism is not left to chance. Four techniques recur:

- **Clock injection** — every `AuthService` is constructed with `now: () => 1_000_000` (or a mutable `clock` variable), so token-expiry and refresh-window boundaries are exact and never depend on the wall clock.
- **Microtask pumping instead of sleep** — stream tests call `_pump()` (`Future<void>.delayed(Duration.zero)`) rather than fixed sleeps, satisfying the rubric's "sleepy test" prohibition while still draining the event loop.
- **Temp-directory isolation** — the file-backed store test allocates a unique `/tmp` directory per run and deletes it in `tearDown`, so no test touches a shared filesystem path.
- **Seeded shape-mismatch stores** — `_sessionWithoutAuthJson()` and `_sessionWithPayload('{"broken"')` hand-seed a store with a missing `authJson` key or corrupted JSON, exercising the decode-failure seams without any I/O.

```mermaid
flowchart TD
    subgraph Doubles["In-memory doubles (collaborators)"]
        FP[FakeAuthProvider<br/>scriptable result/error]
        MS[MemorySessions / _SharedSessions<br/>Map-backed SessionPort]
    end
    subgraph Toolkit["Determinism toolkit"]
        CLK[Injected now clock]
        PUMP[_pump microtask drain]
        TMP[Temp dir per run]
        SEED[Seeded shape-mismatch store]
    end
    AS[Real AuthService] --> FP
    AS --> MS
    AS --> CLK
    TS[Stream tests] --> PUMP
    FS[FileSessionStore test] --> TMP
    MS --> SEED
```

The rubric this strategy targets treats a **non-deterministic** test (real clock, real random, real sleep, order dependence) as a `MED` smell and a **tautological assertion** (asserting a double returns what the test configured it to return) as `HIGH`. The doubles are therefore always paired with an assertion about the *subject's* behavior — that the refreshed token was persisted back, that a failed sign-in persisted nothing, that a re-subscribing listener receives the current credential exactly once — never about the double's own configuration.

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L15-L28), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L390-L458), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L470-L507), [tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L96-L119)

## Mutation Testing: Proving the Tests Bite

A green suite is not evidence, and the fleet treats that as a first principle. The `mutation_test` package is pinned as a dev-dependency at `^1.8.0` (raised from the init-generated `^1.0.0` so a future `zfa tdd verify` composes with the toolchain's v1.8.0+ report parser), and the TDD profile records it as the opt-in mutation tool alongside `dart test --coverage`. But the operative mechanism in this repository is the **deliberate-mutant sweep**: for each behavior, a single small change is injected into the subject, the targeted test must flip from green to red, and the subject is restored byte-for-byte.

The protocol is strict by construction. For every behavior the runner demands a **baseline PASS on the clean tree**, an **observed FAIL with the mutant injected**, and a **revert PASS** verified by `git checkout --` plus content comparison; it refuses to proceed if a baseline fails, if a mutant's anchor is not unique in its file, or if a revert drifts. The core feature's matrix records **18/18 mutants killed, 0 survived** — each row naming the behavior, the exact mutation (for example, `_needsRefresh` boundary weakened from `>=` to `>`, or the composition root degraded from `registerLazySingleton` to `registerFactory`), and the three-state verdict.

| Mutant class | Example injection | Behavior that kills it |
| --- | --- | --- |
| Boundary inversion | `>=` → `>` in the refresh window | U2 (exact-window refresh) |
| Guard removal | `revoke`'s `.catchError((_) {})` dropped | U7 (best-effort sign-out) |
| Escape inversion | null-expiry tokens force-refresh | U3 (null-expiry never refreshes) |
| Identity degradation | `registerLazySingleton` → `registerFactory` | U18 (lazy-singleton identity) |
| Serializer drift | generated `toJson` maps `updatedAt` from `createdAt` | U16 (full-field round-trip) |

```mermaid
flowchart LR
    A[Behavior test<br/>green on clean tree] --> B[Inject one mutant]
    B --> C{Test fails?}
    C -- no --> X[SURVIVED<br/>HIGH finding]
    C -- yes --> D[Revert byte-for-byte]
    D --> E{Suite green?}
    E -- no --> X
    E -- yes --> F[KILLED<br/>recorded in mutant-run.md]
```

The audit grades the result with a **mutation score plus a survivor list**, and a survivor inside a behavior marked `DONE` is a `HIGH` finding — the test does not test what it claims. The verification record for the core feature reports `mutation_score: 100`, `mutants_survived: 0`, and a tooling note bounding the scope to `lib/src/auth_service.dart` plus the generated `AuthSession` serializers, so the score is comparable next time rather than an unscoped number. The android adapter's record follows the same discipline with a 3/3 sweep and one honestly recorded survived-then-injected mutant.

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L18-L25), [tdd-profile.md](.specify/memory/tdd-profile.md#L5-L29), [mutant-run.md](specs/001-auth-port/tdd/mutant-run.md#L1-L30), [verification.md](specs/001-auth-port/tdd/verification.md#L15-L18), [verification.md](specs/001-auth-port/tdd/verification.md#L88-L96), [tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L131-L168)

## The CI Gate and the Concurrency Guard

The strategy is enforced by a package-matrix CI job that runs `analyze` and `test` per member, with the single Flutter member (`zuraffa_auth_firebase`) routed through the `flutter` lane because its plugin plumbing cannot resolve under plain `dart` tooling — even though its `lib/` and `test/` behavior is pure Dart over scripted seams. Test concurrency is capped at **2** everywhere (`dart test -j 2` / `flutter test --concurrency=2`) because one un-capped `flutter test` fan once starved the shared host's services; the cap is a fleet guard, not a performance tweak, and `flutter test` ignores `dart_test.yaml` entirely so the flag is the only lever.

The local `dart_test.yaml` carries `concurrency: 4` and a `30s` timeout for developer machines, but CI passes `-j 2` explicitly and the AGENTS.md guard forbids raising it on a host that also runs the forklift pool. The 30-second timeout is what makes the in-memory, no-I/O suite hermetic: because no test touches the filesystem or a real clock, the whole suite completes far inside the window.

| Context | Runner | Concurrency | Config source |
| --- | --- | --- | --- |
| CI (per member) | `dart test` / `flutter test` | `-j 2` / `--concurrency=2` | workflow step flags |
| Local default | `dart test` | `4` | `dart_test.yaml` |
| Fleet guard | any host with the forklift pool | never raise above `2` | AGENTS.md |

Sources: [test.yml](.github/workflows/test.yml#L31-L100), [dart_test.yaml](packages/zuraffa_auth/dart_test.yaml#L1-L9), [AGENTS.md](AGENTS.md#L217-L237)

## Meta-Tests: The Suite That Tests the Tooling

A distinctive layer of the strategy is the set of tests whose *subject is the toolchain itself*. The **spec-grammar conformance guard** runs the `zuraffa-1.0` grammar check on every `dart test`, and its most mutation-like test corrupts a conformant fixture in two places (the template-version pin and a scenario's `**Type**` marker) and asserts the report yields **exactly two violations, each naming its element** — a self-checking proof that the guard is neither silent nor noisy. The **fresh-clone hygiene test** copies the fleet pubspecs and the strip script into a temp tree, runs the blessed `strip_fleet_overrides.sh` there, and asserts every remaining override path resolves *inside* the repo and that the strip is idempotent — testing the CI setup rather than the working tree, because the fleet tooling legitimately re-adds the sibling stanzas on the maintainer machine. The **bootstrap smoke test**, generated by `zfa tdd init`, proves the pure-Dart runner is wired and green on day zero.

These meta-tests matter because they close the loop the mutation sweep opens: the sweep proves the *feature* tests bite, and the meta-tests prove the *harness* around them (grammar, publish graph, fresh-clone resolution) has not silently drifted.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L143-L173), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L85-L114), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L167-L200), [bootstrap_smoke_test.dart](packages/zuraffa_auth/test/bootstrap_smoke_test.dart#L1-L16)

## Extending the Strategy and Reading Onward

When you add a fourth adapter, the recipe is to reuse the `_ScriptedChannel` shape verbatim, inject it through the channel constructor, and add the package to the CI matrix — the scripted seam, the in-memory doubles, and the deliberate-mutant sweep all transfer unchanged because they target the constructor contract, not the platform. The full TDD lifecycle that produces the test lists, cycle logs, and verification records behind every claim on this page is documented in [The TDD Extension Lifecycle: Test Lists, Cycle Logs, and Verification Records](26-the-tdd-extension-lifecycle-test-lists-cycle-logs-and-verification-records), and the spec-grammar machinery these meta-tests guard is explained in [The Spec-Grammar Conformance Guard and the Semantic Freeze](25-the-spec-grammar-conformance-guard-and-the-semantic-freeze). To see the seams in the context of the architecture they protect, read [Architecture Overview: Pure-Dart Port, Pluggable Providers, Platform Adapters](8-architecture-overview-pure-dart-port-pluggable-providers-platform-adapters) and [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing); to run the gate these tests feed, see [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh).