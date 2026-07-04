# Network Runtime Review Remediation Design

Status: approved

## Context

The July 3 multi-agent review found no Critical or High defects in the dual-platform network framework. The remaining work is runtime-contract hardening and CI reproducibility: upload final progress delivery, client close/cancel semantics, Android response collection cancellation, real-backend fail-closed inputs, Android Gradle supply-chain state, and missing cross-platform contract fixtures.

This design excludes URL, host, path, and baseURL input-defense issues by request.

## Decisions

1. Upload progress uses a strong terminal contract. If an upload endpoint succeeds and response decoding succeeds, a registered progress callback must receive final `1.0`. Intermediate upload progress remains strictly below `1.0`. Failure, cancellation, HTTP status failure, and decoder failure must not emit final `1.0`.
2. `NetworkClient.close()` remains a lifecycle gate. For borrowed/shared transports, close does not own the shared transport. The behavior must be documented and tested rather than silently over-closing shared resources.
3. Android response body collection should observe cancellation during collection, not only rely on socket cancellation.
4. Existing Android Gradle dirty changes are treated as an intended upgrade candidate. We will formalize them by restoring wrapper checksum and validating lock/config state, not by reverting user changes.
5. Real-backend test verification codes must fail closed in CI and explicit real-backend mode. Local convenience defaults require an explicit opt-in variable.
6. New cross-platform fixtures should lock the reviewed runtime contracts without expanding public API.

## Architecture

Runtime changes stay behind existing internal seams: Swift `NetworkProgressRelay`/`EndpointPipeline`, Kotlin `ResponseBodyCollector`/`OkHttpNetworkTransport`, and app real-backend support. No new public network API is introduced.

Contract hardening adds shared fixture files under the existing `NetworkContractFixtures` pattern and platform-specific fixture tests. Where an item is intentionally platform-specific, the fixture includes an explicit difference reason rather than hiding it in prose.

## Phases

1. Upload progress terminal delivery: make queued iOS progress deliver final `1.0` after success and add dual-end contract coverage.
2. Close and cancellation semantics: document and test borrowed-client close behavior on both platforms; do not over-close shared owners.
3. Android body collector cancellation: add a cancellation signal to collection and prove synthetic bodies stop quickly.
4. CI and real-backend reproducibility: formalize Gradle wrapper checksum and fail closed on missing verification code in CI/real-backend mode.
5. Shared fixture and docs sweep: add fixtures for upload progress, timeout profile, and HTTP status error body where current coverage is local-only.

## Testing

Every phase uses TDD:

- Write one behavior test first.
- Run it and confirm it fails or would fail against the reviewed behavior.
- Implement the minimal production change.
- Run focused tests.
- Run affected package/unit gates.
- Dispatch subagent spec and code-quality review after each phase.

## Out Of Scope

- URL, host, path, and baseURL input-defense work.
- New public retry or endpoint APIs.
- Broad app architecture refactors unrelated to the reviewed runtime findings.
