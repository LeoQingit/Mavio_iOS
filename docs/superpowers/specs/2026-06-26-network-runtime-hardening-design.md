# Network Runtime Hardening Design

## Goal

Harden the iOS and Android network frameworks against runtime replay, close/cancellation, and policy drift risks while explicitly excluding caller-supplied URL validation changes from this round.

## Scope

This change set covers framework behavior that can affect production correctness even when callers provide otherwise accepted inputs:

- iOS same-origin redirect replay safety.
- iOS and Android transient transport retry replay semantics.
- Android close/cancellation determinism for queued and active OkHttp calls.
- iOS network header policy centralization for request preparation and logging.
- iOS repository submodule metadata for `Packages/MavioNetwork`.

## Non-Goals

This round does not change caller-input validation policy. The following reviewed items are intentionally deferred:

- Upload URL explicit port validation.
- Upload URL path multi-layer percent-decoding validation.
- `NetworkEnvironment` base URL unsafe-host or URL-shape validation changes.
- Additional literal-host denylist entries such as `192.88.99.0/24`.
- Any product-level decision about which external upload hosts are trusted.

## Decisions

### Same-Origin Redirects

iOS should keep the same-origin redirect requirement, but same-origin alone is not enough. Automatic redirect following must also require a replay-safe request. The intended semantics match the current Android behavior: only `GET` requests with no request body and no upload body may be automatically followed. Non-replay-safe redirects remain fail-closed by returning the original 3xx response to the pipeline, which then applies the endpoint's existing acceptable-status handling.

This avoids silent replay of POST, upload, or body-bearing requests on 307/308 redirects.

### Transient Transport Retry

Explicit `.retryTransientFailures` means the endpoint opts into transient transport retry behavior; it does not mean non-replay-safe traffic can be retried regardless of replay policy. iOS should align with Android: retry is allowed only when the endpoint is replay-safe according to the same replay rules used for automatic replay decisions.

This keeps callers from accidentally turning non-idempotent writes into repeated submissions.

### Android Close and Cancellation

`OkHttpNetworkTransport.close()` must give suspended callers a deterministic terminal result. It must not rely on OkHttp always invoking callbacks for calls that were queued, canceled, or affected by dispatcher shutdown. The transport should own enough per-call state to complete continuations during close/cancellation.

`call.enqueue(...)` should not execute while holding the lifecycle lock. The lock should protect state transitions only; calls into OkHttp should happen outside the critical section.

### iOS Header Policy

Sensitive and protocol-level header names should have a single source of truth on iOS. Request preparation and event logging should depend on that shared policy instead of maintaining separate lists. The behavior should remain equivalent unless an existing list is missing a name that the shared policy already treats as sensitive or protocol-owned.

This is a drift-prevention change, not a new caller-facing feature.

### iOS Submodule Metadata

The iOS root repository should include a `.gitmodules` entry for `Packages/MavioNetwork` matching the existing gitlink. A fresh clone should be able to initialize the network package submodule using normal Git submodule workflows.

## Architecture

The implementation should stay close to existing framework boundaries:

- Redirect safety belongs beside the existing URLSession redirect delegate on iOS.
- Retry replay semantics belong in transport retry policy and should reuse existing endpoint replay concepts rather than adding a second ad hoc rule set.
- Android close determinism belongs inside the OkHttp transport lifecycle state, not in callers.
- Header policy belongs in the iOS network core, with request preparation and logging using it as a shared dependency.
- Repository metadata is a root-level Git configuration fix.

No new networking dependency is required.

## Testing Strategy

Tests should be behavior-oriented and use public or package-level integration paths already used by the network test suites.

- iOS redirect tests should prove same-origin GET redirects still work and same-origin POST/body/upload redirects are not automatically followed.
- Retry tests should prove `.retryTransientFailures` does not retry endpoints whose replay policy forbids replay, while replay-safe endpoints still retry transient transport failures.
- Android transport tests should cover close while a call is registered-but-not-enqueued, queued, and active, and should assert suspended callers complete rather than hang.
- Header policy tests should verify request preparation strips protocol-owned headers and logging redacts sensitive headers through the same policy.
- Git metadata verification should confirm `git submodule status --recursive` no longer fails because of a missing `.gitmodules` mapping.

## Acceptance Criteria

- iOS no longer auto-follows same-origin redirects for non-replay-safe requests.
- iOS and Android agree that transient retry is still gated by replay safety.
- Android close/cancellation paths complete suspended network calls deterministically.
- iOS request preparation and event logging use one shared header policy.
- iOS root has valid submodule metadata for `Packages/MavioNetwork`.
- Relevant Swift and Gradle test suites pass.

## Risks

The redirect and retry changes are intentionally stricter. If any production endpoint was relying on automatic replay of non-idempotent traffic, it will now surface the redirect or transport failure instead of replaying. Current review found no production source endpoint using `.retryTransientFailures`, so the retry risk is expected to be low.

Android close behavior may affect tests that currently encode blocking close semantics. The implementation should preserve the existing public `close()` shape while removing hangs and lock-bound external calls.
