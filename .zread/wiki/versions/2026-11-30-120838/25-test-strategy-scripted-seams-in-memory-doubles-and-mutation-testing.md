This page explains *why* the zuraffa_auth suites look the way they do: every test in the fleet drives production code through a seam that already exists in the architecture, every double is a hand-written in-memory script rather than a mocking framework, and every behavioral claim is backed by a killed mutant rather than a green line. Understanding this changes how you read the suites — a green run here is evidence, not decoration, because the repository treats "a green suite is not evidence" as a first principle and grades itself against a written rubric. The scope is the test layer across all six packages: the port-level fakes in `zuraffa_auth`, the scripted channel in each platform adapter, the shared-envelope fake in `zuraffa_auth_platform`, the two scripted seams in the Firebase path, and the per-feature TDD evidence files under `specs/*/tdd/`.

Sources: [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L1-L12), [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L21-L29)

## The Architectural Precondition: Test Seams Are Production Seams

The strategy works because the production design was built with injectable boundaries, not because the tests are clever. Four abstract surfaces carry the entire testability load: `AuthProvider` (the identity backend port), `SessionPort` from `zuraffa_session` (persistence), `FirebaseAuthGateway` (the Firebase runtime), and the plain `ChannelInvoke` function type that every platform channel wraps. None of these were introduced for testing; each is a documented architectural contract, and the test double is simply another implementation of it.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L44-L56)

The diagram below shows the substitution points. Read it as "the same graph, with the outermost node swapped": the service, the provider, the store and the envelope are always the real production objects; only the transport at the edge is scripted.

```mermaid
graph TD
    subgraph Root["zuraffa_auth (pure Dart)"]
        AS["AuthService<br/>real, unmodified"]
        SP["SessionPort"]
        AP["AuthProvider"]
        FG["FirebaseAuthGateway"]
    end
    subgraph Doubles["In-memory doubles (test-side)"]
        MS["MemorySessions<br/>Map&lt;String, PortableSession&gt;"]
        FP["FakeAuthProvider<br/>scriptable result / error"]
        FW["FakeFirebaseGateway<br/>responses / errors / event bus"]
    end
    subgraph Adapters["Platform + Firebase packages"]
        ENV["PlatformAuthEnvelope<br/>real, unmodified"]
        CH["Android / iOS / macOS Channel<br/>real, unmodified"]
        SCP["_ScriptedChannel<br/>records calls, replays latency"]
    end
    AS --> SP
    AS --> AP
    FGP["FirebaseAuthProvider"] --> FG
    AS -.-> FGP
    SP -.-> MS
    AP -.-> FP
    FG -.-> FW
    CH --> ENV
    ENV --> SCP
```

The consequence is a hard rule the suites obey: **tests never reach into private members or generated files.** The verification notes for the port feature state it explicitly — the suite exercises the real public API only, and even the two mutants that target generated serializers are injected by the matrix runner while the tests themselves stay on the public surface. That is what makes the suites insensitive to refactoring, one of the properties the rubric grades.

Sources: [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L73-L82), [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L125-L129)

## Anatomy of a Scripted Seam

A scripted seam is a test double with exactly three capabilities: it **records** what production sent, it **replays** a canned scenario (success payload, typed error, or latency), and it **exposes** what it recorded so a test can assert on the interaction. The `_ScriptedChannel` in the Android suite is the canonical form — eleven lines that stand in for the native embedder.

```dart
class _ScriptedChannel {
  final Duration latency;
  final Object? Function(String method, Map<String, Object?> args)? handler;
  final calls = <String>[];
  final argsLog = <Map<String, Object?>>[];

  _ScriptedChannel({this.handler, this.latency = Duration.zero});

  Future<Object?> invoke(String method, Map<String, Object?> args) async {
    calls.add(method);
    argsLog.add(args);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return handler!(method, args);
  }
}
```

Two design decisions inside those eleven lines deserve attention. First, `latency` is a *constructor parameter*, not a `sleep` in the test body — the timeout tests configure an 80 ms latency against a 10 ms envelope window, so the slow path is deterministic and the assertion is about the envelope's policy, not about wall-clock luck. Second, `argsLog` preserves the full argument map, which is what lets a test assert that the request carried context metadata (Android's `packageName`/`signatureHash`, macOS's `dataProtection` flag and partition owner, iOS's keychain `accessibility`) rather than merely that a call happened.

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L17-L34), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L197-L218), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L343-L370)

The `_ScriptedChannel` shape is deliberately duplicated, near byte-for-byte, across the Android, iOS and macOS suites. That is not an oversight: the platform-core refactor's decisive acceptance criterion was that all three adapter suites pass with their test files **byte-for-byte unchanged**, so the duplication is the recorded proof that the migration was behavior-invisible.

Sources: [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L18-L36), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L17-L35), [specs/006-platform-core/tdd/verification.md](specs/006-platform-core/tdd/verification.md#L22-L29)

The Firebase path needs a richer double because its seam is bidirectional — request/response *plus* an event stream. `FakeFirebaseGateway` therefore adds a broadcast `StreamController`, an `emit`/`emitError` pair, and a `replayCurrentFirst` flag that models the real plugin protocol (a fresh listener receives the current credential before live events). The flag defaults to off so ordinary tests script a bare live stream, and one dedicated test flips it on to prove the provider does not double-deliver a snapshot on re-subscription.

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L406-L468), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L191-L222)

| Double | Package | Stands in for | Scriptable dimensions |
| --- | --- | --- | --- |
| `FakePasswordProvider` | `zuraffa_auth` | a password backend | credential accept/reject, refresh call count, revoke log |
| `FakeAuthProvider` | `zuraffa_auth` | any `AuthProvider` | `signedIn` result, `refreshedToken`, `refreshError`, `revokeThrows`, call counters |
| `MemorySessions` / `_SharedSessions` | `zuraffa_auth` | `SessionPort` | seedable map, including malformed payloads |
| `_ScriptedChannel` | android / ios / macos | the native embedder | handler, latency, call log, args log |
| `FakeFirebaseGateway` | `zuraffa_auth` | the Firebase runtime | per-method responses, per-method errors, event stream, current-first replay |
| `_ScriptedInvoke` / `_ScriptedListen` | `zuraffa_auth_firebase` | the plugin layer | responses, errors, a `hang` set for timeouts, event emission |
| `_FakeAdapterException` + `_androidMapper` | `zuraffa_auth_platform` | the calling adapter | its own exception type and recoverable-code set |

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L206-L251), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L390-L458), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L293-L324), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L8-L40)

Note what is absent: `mocktail` appears in the root `pubspec.yaml` dev dependencies and nowhere else in the repository — no test imports it. The doubles are hand-written because the seams are small enough that a recording closure beats a generated mock, and because a hand-written fake can be *seeded* with shapes no mock setup would naturally produce (a session with no `authJson` key, a `'{"broken"'` payload).

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L18-L25), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L354-L388)

## Determinism: Frozen Clocks, In-Memory Stores, and Pumped Microtasks

Every source of nondeterminism the rubric lists — real clock, real random, real network, real sleep, execution-order dependence — is engineered out. `AuthService` takes `now: () => int`, and every test passes a literal: `now: () => 1_000_000`. The refresh-window boundary test then constructs a *second* service at `1_040_000` with a `10_000` ms window so that `now + window == expiresAt` exactly, pinning the inclusive comparison at the boundary rather than near it.

Sources: [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L17-L37), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L61-L76)

Persistence is exercised through `SessionPort` with an in-memory map, matching how production wires `FileSessionStore` without touching the filesystem — which is what keeps the suite hermetic under `dart_test.yaml`'s 30-second timeout with `retry: 0`. The one suite that does use the filesystem (`auth_test.dart`) allocates a unique temp directory per test via a monotonic sequence counter and deletes it in `tearDown`, so the "restart survival" test is a real file-backed round trip without cross-test coupling.

Sources: [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L79-L82), [dart_test.yaml](packages/zuraffa_auth/dart_test.yaml#L1-L9), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L25-L28), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L197-L204)

Async stream assertions use an explicit microtask pump — `Future<void>.delayed(Duration.zero)` — instead of a fixed sleep. This is the "wait on a condition, not on a duration" rule in practice: the pump yields the event loop once so the broadcast controller can deliver, and the assertion then reads a concrete list.

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L507-L507), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L326-L331)

## Suite Map

The fleet runs as a package matrix in CI, one job per member, each executing `dart analyze --fatal-infos lib test` followed by the test runner; the single Flutter member (`zuraffa_auth_firebase`) switches to `flutter analyze` / `flutter test` because plugin plumbing cannot resolve under plain `dart` tooling. Concurrency is capped at 2 by an explicit flag in the workflow, a fleet guard recorded in `AGENTS.md` after an un-capped fan once starved the shared host.

Sources: [.github/workflows/test.yml](.github/workflows/test.yml#L31-L100), [AGENTS.md](AGENTS.md#L217-L237)

| Package | Test file | Declared cases | Runner |
| --- | --- | --- | --- |
| `zuraffa_auth` | `auth_test.dart` | 11 | `dart test` |
| `zuraffa_auth` | `auth_service_suite_test.dart` | 18 | `dart test` |
| `zuraffa_auth` | `firebase_auth_provider_test.dart` | 17 | `dart test` |
| `zuraffa_auth` | `spec_grammar_conformance_test.dart` | 18 | `dart test` |
| `zuraffa_auth` | `bootstrap_smoke_test.dart` | 1 | `dart test` |
| `zuraffa_auth_platform` | `platform_auth_envelope_test.dart` | 11 | `dart test` |
| `zuraffa_auth_platform` | `fresh_clone_hygiene_test.dart` | 3 | `dart test` |
| `zuraffa_auth_android` | `android_auth_adapter_test.dart` | 24 | `dart test` |
| `zuraffa_auth_ios` | `ios_auth_adapter_test.dart` | 25 | `dart test` |
| `zuraffa_auth_macos` | `macos_auth_adapter_test.dart` | 26 | `dart test` |
| `zuraffa_auth_firebase` | `firebase_auth_channel_test.dart` | 14 | `flutter test` |

Counts are `test(...)` declarations and understate generated cases where a single declaration sits inside a `for` loop — the Firebase channel's taxonomy group declares one test and produces three. Treat them as relative weight, not as the runner's tally.

Sources: [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L91-L111), [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L1-L10)

Two suites in this table are not about auth behavior at all, and their presence is the clearest signal of how the repository thinks about tests. `bootstrap_smoke_test.dart` asserts `expect(true, isTrue)` — its subject is the toolchain, proving on day zero that `dart test` resolves `package:test` and runs to green. `fresh_clone_hygiene_test.dart` copies the fleet pubspecs into a temp tree shaped like the repo, runs the blessed `strip_fleet_overrides.sh` there, and asserts every remaining `dependency_overrides` path resolves inside the repo — testing the *setup script* rather than the working tree, because on a maintainer checkout the fleet tooling legitimately re-adds the out-of-repo stanzas.

Sources: [bootstrap_smoke_test.dart](packages/zuraffa_auth/test/bootstrap_smoke_test.dart#L1-L15), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L85-L114), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L135-L165)

## Mutation Testing: The Deliberate-Mutant Protocol

Coverage counts execution; mutation testing asks whether a change to that line would have been caught. The repository's answer, recorded in the rubric, is that mutation testing is "the only mechanical answer to are these tests real," and it is what catches tautologies and vacuous assertions that read fine. Because the pinned `mutation_test` dev dependency is not yet automated into the loop, the fleet uses the documented fallback: **deliberate mutants on a sample**, one small semantic change per behavior, observed failing, reverted byte-for-byte.

Sources: [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L131-L168), [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L88-L97)

```mermaid
flowchart LR
    A["Pick behavior<br/>from test-list.md"] --> B["Baseline run<br/>must PASS clean"]
    B -->|fails| X["Stop:<br/>suite not green"]
    B -->|passes| C["Inject one mutant<br/>invert / drop / weaken"]
    C --> D["Targeted run via<br/>profile single command"]
    D -->|passes| S["SURVIVED<br/>record honestly"]
    D -->|fails| K["KILLED"]
    S --> R["Re-inject at<br/>the real seam"]
    R --> D
    K --> V["Revert with<br/>git checkout --"]
    V --> W["Byte-for-byte<br/>verify + re-run green"]
    W --> A
```

The protocol has three refusal conditions built in, which is why the resulting matrix is trustworthy by construction rather than by assertion: the runner refuses to proceed if the baseline test fails on the clean tree, if a mutant's anchor is not unique in its file, or if a revert drifts from the pre-injection copy.

Sources: [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L31-L44)

Each feature records its sweep as a markdown matrix under `specs/<feature>/tdd/mutant-run.md`, with one row per behavior and columns for baseline, mutant observation, revert and verdict. The port feature's matrix is the largest at 18 rows; the entries read as a catalogue of the exact bugs the suite is designed to catch — `_needsRefresh` boundary weakened from `>=` to `>`, the null-expiry escape inverted, `signOut`'s `.catchError((_) {})` removed, the default store's map made `static` so instances leak sessions, `registerLazySingleton` degraded to `registerFactory`.

Sources: [mutant-run.md](specs/001-auth-port/tdd/mutant-run.md#L1-L30)

| Feature | Scope of the sweep | Result |
| --- | --- | --- |
| `001-auth-port` | `auth_service.dart` + generated `AuthSession` serializers | 18/18 killed |
| `002-spec-grammar-refit` | the conformance checker (behaviors with no natural red) | 4/4 killed |
| `003-android-auth-adapter` | taxonomy label, context merge, corrupt-payload guard | 3/3 killed |
| `004-ios-auth-adapter` | targeted sweep | 3/3 killed |
| `005-macos-auth-adapter` | targeted sweep | 3/3 killed |
| `006-platform-core` | the new envelope machinery | 2/2 killed |

Sources: [specs/006-platform-core/tdd/mutant-run.md](specs/006-platform-core/tdd/mutant-run.md#L1-L15), [mutant-run.md](specs/002-spec-grammar-refit/tdd/mutant-run.md#L1-L23), [specs/004-ios-auth-adapter/tdd/verification.md](specs/004-ios-auth-adapter/tdd/verification.md#L15-L16)

The most instructive rows are the ones that **survived**. The Android cycle 4 mutant removed the sign-in call-site context merge and survived, because `_invoke` merges the context itself — the mutant removed a duplication, not the feature. It was recorded honestly and re-injected at the real seam, where it was killed. The grammar-refit sweep has the same shape: a single-occurrence removal left the frozen topic still asserted via a story title, survived as expected, and was re-injected against all occurrences. A survivor inside a behavior marked `DONE` is a `HIGH` finding under the rubric; a survivor caused by a bad injection is a tooling note. The distinction is the whole value of writing the matrix down.

Sources: [cycle-log.md](specs/003-android-auth-adapter/tdd/cycle-log.md#L47-L56), [mutant-run.md](specs/002-spec-grammar-refit/tdd/mutant-run.md#L16-L19), [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L141-L148)

## Red Evidence and the Fail-Closed Verdict

Mutation strength is only half the audit. The other half is **test-first evidence**, classified per behavior as `PROVEN` (cycle log records the red command and its failure output, and history shows the test landing with or before the source), `LIKELY`, `TEST_AFTER`, `NO_TEST`, or `NOT_APPLICABLE`. Greenfield packages produce the cheapest honest red: the suite is written against compiling stubs and 21 Android behaviors were observed failing with `UnimplementedError` before any implementation existed. The brownfield port feature could not produce that, so it used the deliberate-mutant route to establish each red.

Sources: [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L46-L56), [specs/003-android-auth-adapter/tdd/verification.md](specs/003-android-auth-adapter/tdd/verification.md#L22-L38), [specs/001-auth-port/tdd/test-list.md](specs/001-auth-port/tdd/test-list.md#L13-L24)

Each feature closes with a `verification.md` whose YAML front matter is the machine-readable verdict. The shape is uniform across the fleet, and it fails closed: when evidence is missing, the verdict is not "pass by default."

| Field | Meaning | Example |
| --- | --- | --- |
| `verdict` | `PASS` / `PASS_WITH_GAPS` / `FAIL` / `BLOCKED` | `PASS` |
| `behaviors` / `proven` | behaviors derived vs. behaviors with red evidence | `18` / `18` |
| `high_smells` | rubric `HIGH` findings | `0` |
| `criteria_covered` / `criteria_total` | FRs with an end-to-end test | `8` / `8` |
| `mutation_score` | kill rate, with scope stated | `100` (18/18 killed) |
| `real_device` | why no device was needed | "the channel is an injected seam" |

Sources: [specs/001-auth-port/tdd/verification.md](specs/001-auth-port/tdd/verification.md#L1-L19), [specs/006-platform-core/tdd/verification.md](specs/006-platform-core/tdd/verification.md#L1-L20), [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L189-L199)

`real_device: not applicable` is not an excuse in these files; it is a design claim. The Android, iOS and macOS verification records all state that the native embedder is out of scope and that the typed contracts plus the **real root `AuthService`** are exercised end to end over the scripted seam. The acceptance groups make good on that: `A1` drives sign-in → persist → restore through the real service, `A2` pushes a typed `user_cancelled` from the scripted channel all the way out to the caller, and `A3` simulates a restart by constructing a fresh service and store over the same scripted persistence while the credential handler now refuses with `no_credentials`.

Sources: [specs/004-ios-auth-adapter/tdd/verification.md](specs/004-ios-auth-adapter/tdd/verification.md#L17-L19), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L437-L462), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L489-L538)

The rubric also enumerates the smells the audit hunts for, and reading the list is the fastest way to understand the house style. `HIGH` findings include tautological assertions (asserting a double returns what the test configured it to return), re-implemented expectations, doubled subjects, over-mocked collaborators, vacuous assertions, conditional logic in the test, and always-skipped tests. `MED` findings include implementation coupling, assertion roulette, magic values, mystery guests, non-determinism and sleepy tests. Every design choice described above maps onto one of those lines.

Sources: [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L96-L119)

Traceability is mechanical rather than narrative. `tdd/traceability.md` carries a `spec-hash` and a statement table mapping each AC and FR to a behavior id, and the verifier re-checks the hash — a spec edited after planning is drift and requires re-planning. A `traces` value pointing at a test that does not exist is a `HIGH` finding, because the list would be lying about coverage.

Sources: [traceability.md](specs/006-platform-core/tdd/traceability.md#L1-L23), [.specify/extensions/tdd/templates/tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L170-L184)

## Writing a Test in This Style

The recipe is fixed enough to follow mechanically. Start from the behavior's row in the feature's `test-list.md`, identify which of the four seams the behavior crosses, then compose the real object graph with a double only at that seam.

1. **Choose the seam, not the mock.** If the behavior is about token lifetime, the seam is `AuthProvider` and the clock; if it is about decode or taxonomy, the seam is `ChannelInvoke`; if it is about the Firebase runtime, the seam is `FirebaseAuthGateway`.
2. **Freeze the clock.** Pass `now: () => <literal>` to `AuthService` and derive every expectation from that literal.
3. **Script the edge.** Give the double a `handler`, a `latency`, a `calls` log and an `argsLog` — and drive the async path with a zero-duration pump rather than a sleep.
4. **Assert the value and the interaction.** The suites routinely assert both the mapped result and the recorded call (`expect(scripted.calls, ['getCredential'])`), which is what makes a dropped or reordered call visible.
5. **Prove it bites.** Inject one mutant, run the single test via the profile's command, observe the failure, revert with `git checkout --`, and record the row in `mutant-run.md`.

Sources: [.specify/memory/tdd-profile.md](.specify/memory/tdd-profile.md#L14-L29), [specs/001-auth-port/tdd/test-list.md](specs/001-auth-port/tdd/test-list.md#L26-L45), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L252-L287)

One caveat to carry into a new adapter: `dart_test.yaml` exists only in the root package and sets `concurrency: 4`, while CI and the fleet guard pass `-j 2` / `--concurrency=2` explicitly. `flutter test` ignores `dart_test.yaml` entirely, so for the Firebase member the flag is the only lever. Pass the flag every time and never raise it on a host that also runs the PR pool.

Sources: [dart_test.yaml](packages/zuraffa_auth/dart_test.yaml#L1-L9), [AGENTS.md](AGENTS.md#L223-L236), [.github/workflows/test.yml](.github/workflows/test.yml#L93-L100)

## Where to Go Next

The seams described here are documented in depth elsewhere: [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures) for the provider contract the fakes implement, [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events) for the bidirectional Firebase double, [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) for the machinery the platform fake exercises, and [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables) for the tables the taxonomy tests iterate. For the governance side of the same evidence trail, read [Spec-Grammar Conformance Guard and Semantic Freeze](24-spec-grammar-conformance-guard-and-semantic-freeze) and [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar). To run all of this offline before pushing, see [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh).