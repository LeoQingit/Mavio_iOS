# Network Post-Review Remediation Design

## Context

The latest multi-agent review found no Critical issues, but did find runtime, secret-handling, contract, CI, and test-hardening gaps across the iOS and Android network framework worktrees. URL/host/path/baseURL input-defense items remain explicitly deferred.

## Approach

Use conservative, parity-preserving fixes with no new public API unless the existing public surface is already accidental. The highest-priority path is runtime correctness and secret containment, followed by CI reproducibility and contract/test hardening.

## Design

1. Runtime lifecycle gates: iOS `EndpointPipeline` receives a lifecycle open-check closure and rechecks it before preparation, before network attempts, and before every retry/replay recursion. Closing a client must reject any later attempt even when a retry sleep, HTTP retry, or 401 replay was already in progress.
2. Secret handling: real-backend scripts resolve verification codes with the same precedence on both platforms, fail closed by default, inject secrets into test processes without printing raw values, and redact secret-bearing command rendering on timeout.
3. Android instrumentation: avoid passing verification codes through instrumentation runner arguments that appear in UTP artifacts. Use a device-local file path argument plus pushed secret file, then delete it after the run.
4. Gradle/JDK reproducibility: align Kotlin/Gradle entrypoints enough that parent and standalone network-module lockfiles do not drift; pass shared fixture paths through daemon-stable Gradle properties; make JDK >=17 discovery consistent.
5. Runtime fixtures: convert over-specific progress arrays into invariant-driven cases, add Mavio 401 unauthorized coverage, and rename timeout-profile flags so each platform's behavior is explicit.
6. Test hardening: route iOS HTTP-status runtime fixtures through `NetworkClient.send`, strengthen progress queue assertions, remove flaky timing patterns from Android cancellation tests, and make fail-closed verification-code tests assert the exact failure.
7. Replay-sensitive writes: keep 401 reactive replay gated by `EndpointReplayRules`, but disable transient transport/http retry for endpoints carrying one-time codes, password hashes, invite codes, or account deletion unless a server-enforced idempotency contract is present.

## Non-Goals

- Do not repair deferred URL/host/path/baseURL input-defense findings.
- Do not redesign the public retry API.
- Do not introduce server idempotency keys in this remediation batch.

## Verification

Run focused iOS SwiftPM/XCTest tests, Android JVM tests, shell syntax/config checks, and a final multi-agent read-only review of the touched runtime and CI paths.
