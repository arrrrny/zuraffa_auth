## 8.0.0-dev.72 - 2026-12-30

Release 8.0.0-dev.72: core/codegen 8.0.0-dev.72, zorphy 3.11.8, zuraffa_ci 1.5.13, mutation_test 2.0.11, mutation_gate 0.20.2

## 8.0.0-dev.70 - 2026-12-28

Mono-version alignment to 8.0.0-dev.70 (zuraffa_core ^8.0.0-dev.70, zorphy 3.11.7, zuraffa_ci 1.5.12, mutation_gate 0.20.1, mutation_test 2.0.9).

## 8.0.0-dev.66 - 2026-12-25

8.0.0-dev.66 train line (core/codegen/zuraffa/flutter dev.66), zorphy 3.11.4, mutation_gate 0.19.0, mutation_test 2.0.7, zuraffa_ci 1.5.8.

## 8.0.0-dev.63 - 2026-12-23

dev.63 release: zorphy 3.11.2, zuraffa_ci 1.5.7, mutation_test 2.0.5, mutation_gate 0.18.7

## 8.0.0-dev.61 - 2026-12-23

dev.61 release: zorphy 3.11.1, zuraffa_ci 1.5.5, mutation_test 2.0.4, mutation_gate 0.18.6

## 8.0.0-dev.60 - 2026-12-22

dev.60 release: zorphy 3.11.0, zuraffa_ci 1.5.4, mutation_test 2.0.3, mutation_gate 0.18.5

## 8.0.0-dev.59 - 2026-12-21

- Release the `zuraffa_session 8.0.0-dev.58` API: `SessionSnapshot.fromTrusted` / `SessionMeta.fromTrusted` (the #45 fix) are published, so consumers resolving the dev.58 session train compile again (#48).

## 8.0.0-dev.58 - 2026-12-21

- Mono-version fleet alignment to 8.0.0-dev.58; internal dependencies refreshed; xml override 7.1.0.

## 8.0.0-dev.47 - 2026-12-17

8.0.0-dev.47: zorphy 3.9.6 line alignment

## 8.0.0-dev.46 - 2026-12-17

8.0.0-dev.46: carry the closed-upstream fix #2156 so locked consumers can proceed

## 8.0.0-dev.45 - 2026-12-17

Zuraffa 8.0.0-dev.45: zorphy ^3.9.5, zuraffa_core ^8.0.0-dev.45

## 8.0.0-dev.44 - 2026-12-16

Federated workspace release (issue #32): the six packages are one Dart pub workspace (root `pubspec.yaml`, every member `resolution: workspace`) with no committed `dependency_overrides`, and `zuraffa_auth_platform` is renamed `zuraffa_auth_platform_interface`. Every member rides `zuraffa_core ^8.0.0-dev.44`. The platform interface now exposes `AuthPlatformPort` over `ZfaPlatformPort` with a `ZfaPlatformPortRegistry` slot, and each adapter channel registers itself into it. `AuthService` refreshes tokens single-flight through `ZfaTokenRefresher` (concurrent 401s share one mint), and the Android/iOS/macOS adapters implement `SecureCredentialService` over Keystore and Keychain.

## 8.0.0-dev.33 - 2026-12-13

Zuraffa v8 migration (issue #28): every member builds on `zuraffa_core ^8.0.0-dev.33` and `zuraffa_session` v8, entities are regenerated from `zorphy 3.7.0` v3 archetypes, and `get_it` plus the v7 `package:zuraffa` dependency are gone. `AuthModule implements ZfaModule` (id `zuraffa_auth`, `dependsOn {'zuraffa_session'}`) replaces the per-adapter `register.dart` DI roots; every port returns `Result<T, AppFailure>` with a trailing `ZfaContext`, and adapters normalize their native errors into typed `AppFailure`s. The session surface is re-exported through a narrow v8 compatibility layer because the `zuraffa_session 8.0.0-dev.2` barrel still carries a v7 datasource and generated entities that do not compile against the current stack.

## 7.6.1 - 2026-11-20

7.6.1: pub.dev score improvements across the fleet — added a pana-recognized example/README.md to 12 packages (zuraffa_observability, session, storage, graphql, minio, tui, ffi, vendure, flutter, inappwebview, ocr, purchase); cleared all analyzer infos in zuraffa and zuraffa_flutter (deprecated flutter/material.dart -> material_ui, withOpacity -> withValues) for 50/50 static analysis.

## 7.6.0 - 2026-11-19

Fleet release 7.6.0: zuraffa_observability moves its OTel base to dartastic_opentelemetry with a sealed test-capture seam + facade re-exports (issue #4); zuraffa_vendure + zuraffa_graphql adopt graphql_plus ^5.3.0; fleet-wide zorphy/zorphy_annotation raised to ^2.5.1 with all entities regenerated from scratch.

## 7.5.0 - 2026-11-15

Release 7.5.0: Signal-backed view-state migration template with SignalScope ownership (#2076); signal listener/subscription cleanup on eager-delivery throw (#2081, #2083); UseCase/StreamUseCase catch-all SEVERE logs now carry the cause (#2077, #2079); dependencies upgraded and pinned to latest resolvable.

## 7.4.2 - 2026-11-13

- Mono-version fleet alignment to 7.4.2; internal dependencies refreshed; xml override 7.1.0.

## 7.4.1 - 2026-11-11

Fleet release 7.4.1: core adds zfa tunnel (Cloudflare-hosted MCP servers), MCP streamable-HTTP transport with usecase tools, blocking lifecycle hooks (#2032), typed tool param coercion (#2061); whole fleet mono-aligned to 7.4.1.

## 7.3.6 - 2026-11-02

- Mono-version fleet alignment to 7.3.6; internal dependencies refreshed; xml override 7.1.0.

## 7.3.2 - 2026-10-31

Mono-version fleet alignment to 7.3.2: outbound send port lands in zuraffa_intents (shareText/shareFiles behind ShareIntentService); the whole family ships at one version.

## Unreleased

- Issue #30 (delivered slice): one strict root `analysis_options.yaml` inherited by every member (all 33 pre-existing infos it surfaced are fixed), a committed `api.txt` per member checked in CI with `api_summary`, a 100% `zuraffa_mutation_gate` scope over `auth_service.dart` (37/37 mutants killed), least-privilege CI `permissions:`, native-platform adapter jobs, `zorphy_annotation`/`zorphy` aligned to `^3.9.1`, and the two silent catches in `AuthService` replaced by the observable `onBestEffortFailure` hook. The v8 federated-layout migration and `SecureCredentialService` remain blocked on unpublished `zuraffa_core` APIs (#346/#362) and the `zfa plugin` generator (`zuraffa_codegen#751`).

- Fresh-clone setup (#22): `scripts/strip_fleet_overrides.sh` is the blessed CI/dev-clone step — it strips only the out-of-repo `zuraffa`/`zuraffa_session` dev path overrides (the sibling checkouts the fleet tooling regenerates) so `pub get`, `analyze`, `test`, and `publish --dry-run` work on any machine; CI runs it before every member job, and a fresh-clone hygiene test in `packages/zuraffa_auth_platform` pins the behavior.
- Fleet hardening (spec 1205 FR-7…FR-11): new CI workflow (`.github/workflows/test.yml`) runs analyze, test, and a publish dry-run for every federated member, plus a fleet version-consistency check (`scripts/check_fleet_versions.sh`).
- README gains the platform support matrix, the 7.3.0 install guide, and the adoption note (healthy but unconsumed; criteria for re-adoption into zik_zak).
- No member version changed: 7.3.0 stands, and releases continue to ship only via the fleet mono bump (`../zuraffa/scripts/update_fleet.sh`).

## 7.3.0 - 2026-10-28

- Mono-version fleet alignment: the whole zuraffa family ships at 7.3.0 together with the core.
- `zuraffa` dependency constraints unified to ^7.3.0; cross-family constraints move with the release.
- Fleet-wide `dependency_overrides: xml: 7.1.0`; README install guides refreshed to 7.3.0.

## 7.2.0 - 2026-10-28

- Mono-version fleet alignment: the whole zuraffa family now ships at the same version as the core.
- `zuraffa` dependency constraint unified to ^7.2.0 across the fleet.
- zuraffa_storage now wraps the maintained `zuraffa_minio` fork instead of the abandoned `minio` package (xml 7 compatible).
- Fleet-wide `dependency_overrides: xml: 7.1.0` policy; README install guides refreshed to the release version.

# Changelog

## 1.1.1

- Dependency refresh for the whole family: `zuraffa` `^6.3.0` (app, platform) and
  `^6.2.2` (adapters) → `^7.0.0`, and `zuraffa_session` `^1.1.0` → `^1.2.1`, so the
  auth packages resolve alongside zuraffa 7.x consumers.
- The adapters' in-family constraints moved to `zuraffa_auth: ^1.1.1` and
  `zuraffa_auth_platform: ^1.0.1`.
- Republished `zuraffa_auth_platform` as 1.0.1 so the family resolves as a single
  graph (#17).

## 1.0.1

- `zuraffa_auth_platform`: `zuraffa: ^6.3.0` → `^7.0.0`, `zuraffa_auth: ^1.0.0`
  → `^1.1.1`.

Earlier releases are recorded in each package's own `CHANGELOG.md`.
