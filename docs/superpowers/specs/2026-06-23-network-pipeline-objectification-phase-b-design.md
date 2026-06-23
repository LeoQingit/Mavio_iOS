# Network Pipeline Objectification Phase B Design

## Goal

Refactor `NetworkClient+EndpointPipeline.swift` into explicit internal pipeline objects while preserving the current public API and observable networking behavior.

Phase B is an architecture and maintainability remediation. It exists because the endpoint pipeline still concentrates request orchestration, auth retry, transport retry, failure classification, response body limit ordering, decoding diagnostics, logging, cancellation handling, and progress relay behavior in one file.

The refactor must make these responsibilities independently understandable and testable without changing production semantics.

## Current Context

Phase A already tightened the network package API boundary and removed several risky integration seams. The remaining pipeline hotspot is:

- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`

The file currently contains more than one thousand lines and owns:

- public `NetworkClient.send`
- `NetworkClient.refreshTokenIfNeeded`
- request preparation and transport execution
- proactive token reuse and refresh
- refreshable `401` replay
- refresh failure notification
- transport retry and backoff
- HTTP failure classification
- response body limit enforcement ordering
- response decoding and decode diagnostics
- structured event logging
- cancellation logging
- progress relay lifetime

That concentration makes future changes risky because small behavior changes must touch the same state machine.

## Non-Goals

Phase B will not change ordinary public API.

Phase B will not introduce a middleware or interceptor chain.

Phase B will not add HTTP status retry for `429`, `500`, or `503`.

Phase B will not add `Retry-After` behavior.

Phase B will not change `Accept` header behavior.

Phase B will not change the default acceptable status code range or make `304` acceptable by default.

Phase B will not add large-file streaming download APIs.

Phase B will not change auth replay eligibility, token refresh semantics, response body retention limits, cache behavior, cookie behavior, or existing error mappings.

## Alternatives Considered

### Recommended: Explicit Internal Pipeline Object Composition

`NetworkClient.send` remains the public entry point. Internally it creates or delegates to an `EndpointPipeline` object that composes smaller internal collaborators.

This is the selected approach because the existing behavior depends on precise ordering. Explicit calls make that ordering visible in code and easier to test.

### Rejected: Middleware or Interceptor Chain

A chain would be flexible, but it would make auth replay, response body limit enforcement, logging, and retry ordering more implicit. That is the wrong tradeoff for this code path because the current risk is not lack of extensibility; it is accidental behavior drift.

### Rejected: Rewrite the State Machine

A rewrite could produce a cleaner final shape, but it creates avoidable regression risk around cancellation, refresh failure notification, body limits, and retry attempts. Phase B should mechanically extract responsibilities first, then do small cleanup only after tests stay green.

## Approved Design Decisions

Phase B will use explicit internal pipeline objects.

`NetworkClient.send` and `NetworkClient.refreshTokenIfNeeded` remain public behavior entry points.

Auth retry handling returns retry or failure decisions; it does not directly replay requests.

Transport retry handling returns retry decisions; it does not sleep or replay requests.

Logging is split so the pipeline decides when events happen and the recorder constructs safe `NetworkObservationEvent` values.

Failure classification only classifies HTTP failures. Response body limit enforcement order remains explicit in the pipeline.

Decoding support decodes responses and builds safe decode diagnostic summaries. It does not write logs directly.

Implementation will prioritize mechanical extraction and behavior preservation.

## Target Architecture

### `EndpointPipeline`

An internal coordinator for one send operation.

Responsibilities:

- hold dependencies copied from `NetworkClient`
- create and pass a stable request context across attempts
- prepare requests
- execute transport operations
- invoke auth and transport retry decisions
- enforce response body limits in the existing order
- call the decoder runner
- call the event recorder at the existing logging points
- preserve cancellation behavior

It owns the main request loop or recursive attempt orchestration. Other collaborators may decide what should happen next, but only `EndpointPipeline` performs another network attempt.

### `AuthRetryHandler`

An internal collaborator for Mavio auth behavior.

Responsibilities:

- best-effort proactive refresh for Mavio authenticated destinations
- preserve `reuseIfValid` fallback behavior
- preserve `forceRefresh` behavior after refreshable `401`
- decide whether a refreshable `401` should retry with a new token
- preserve refresh failure notification rules
- preserve refresh failure notification exactly-once behavior through existing auth session APIs

It returns decisions such as retry with authorization token, fail with unauthorized body, propagate cancellation, or propagate refresh error. It does not call `EndpointPipeline` and does not execute transport.

### `TransportRetryPolicy`

An internal pure policy for transient transport failures.

Responsibilities:

- keep the existing maximum of three total attempts
- retry only replay-safe requests
- retry only current transient `URLError` cases:
  - `timedOut`
  - `cannotFindHost`
  - `cannotConnectToHost`
  - `dnsLookupFailed`
  - `networkConnectionLost`
  - `notConnectedToInternet`
- keep the current exponential backoff plus jitter calculation
- return retry delay decisions without sleeping

`EndpointPipeline` remains responsible for calling the injected `retrySleeper` and performing the next attempt.

### `EndpointFailureClassifier`

An internal classifier for HTTP failure responses.

Responsibilities:

- classify refreshable Mavio `401` responses as refreshable unauthorized when replay is allowed
- map terminal Mavio failures through the existing `NetworkError.fromHTTPFailure` and unauthorized mapping
- map terminal external failures to `.httpStatus`
- preserve `UnauthorizedFailureBody` metadata behavior

It does not enforce response body limits and does not trigger auth refresh.

The pipeline remains responsible for deciding which status codes are exempt from transport-level response body limit stopping before the transport call starts. That exemption calculation must keep the current inputs, including auth session presence, Mavio refreshable auth, replay eligibility, and whether the request has already retried after refresh.

### `NetworkEventRecorder`

An internal recorder that builds safe structured events and forwards them to the configured `NetworkLogging`.

Responsibilities:

- request events
- response events
- failure events
- cancellation events
- refresh diagnostic events
- safe error category construction
- safe diagnostic summary selection
- URL observation without raw path, query names, query values, fragment values, headers, or body text
- sensitive header presence detection without logging header values

The recorder does not decide when to log. The pipeline keeps event timing explicit.

### `ResponseDecoderRunner`

An internal decoding helper.

Responsibilities:

- call the existing public `ResponseDecoder<Response>`
- preserve `ResponseDecoder` error semantics
- surface cancellation as cancellation
- build safe decode diagnostic summaries containing status code, retained body byte count, original body byte count, truncation flag, decode error kind, and structural coding path metadata only; raw coding path segment names and arbitrary `DecodingError` debugDescription are not logged

It does not own logging and does not expose response body text.

### `NetworkProgressRelay`

The existing progress relay behavior stays internal and keeps current lifecycle semantics. It may remain in the pipeline file or move to its own file if that keeps the pipeline file focused.

## Data Flow

`NetworkClient.send` creates a progress relay and delegates to `EndpointPipeline`.

`EndpointPipeline` creates a request context and begins attempt `1`.

For each attempt:

1. Check cancellation.
2. Ask `AuthRetryHandler` for proactive token behavior when no authorization override is already present.
3. Prepare the endpoint request.
4. Mark response body limit exempt and terminal status codes exactly as today before calling transport.
5. Record request and refresh diagnostic events.
6. Perform the transport call.
7. On transport failure, record failure or cancellation, ask `TransportRetryPolicy` whether to retry, sleep through the injected sleeper if needed, then attempt again.
8. On HTTP response, record response.
9. If status is not acceptable, classify through `EndpointFailureClassifier`.
10. For refreshable unauthorized, ask `AuthRetryHandler` for a retry decision and let `EndpointPipeline` perform the retry if approved.
11. For terminal failures, enforce response body limits at the same point as today and throw the same error type.
12. For acceptable responses, enforce response body limits, then decode through `ResponseDecoderRunner`.
13. On decode failure, record the existing failure event with safe diagnostic summary.

## Behavior That Must Not Drift

Initial refreshable Mavio `401` bodies remain exempt from endpoint body limit enforcement long enough to refresh and retry.

Retried refreshable Mavio `401` responses remain terminal and notify refresh failure before endpoint body limit enforcement.

Mavio `401` without an auth session remains a terminal unauthorized failure and still enforces endpoint body limits.

Transport retry remains limited to current replay-safe transient request failures.

HTTP `429`, `500`, and `503` still do not retry by default.

Cancellation remains surfaced as `CancellationError`, not wrapped as a normal `NetworkError`.

Cancellation events must not also be logged as failure events.

Request IDs must remain stable across retry attempts.

Attempt numbers must remain consistent with current tests.

Logging must not include raw URL path, query keys, query values, fragments, header values, or body text.

Decode diagnostics may include metadata, decode error kind, and structural coding path metadata only; raw coding path segment names and arbitrary `DecodingError` debugDescription are not logged.

## Testing Strategy

Phase B should be implemented with focused red-green-refactor slices around each extraction.

Required verification includes:

- existing full `swift test --package-path Packages/MavioNetwork`
- app `build-for-testing`
- focused auth replay tests for refreshable `401`, one retry only, replay policy, retry unauthorized body limit, and refresh failure notification
- focused transport retry tests for transient failures, non-replay-safe requests, cancellation during sleep, and no HTTP status retry
- focused logging tests for request, response, failure, cancellation, refresh diagnostic, and sensitive redaction behavior
- focused decode diagnostic tests for body metadata and absence of raw body text
- source or behavior checks that public API remains unchanged for ordinary consumers

## Implementation Approach

Use mechanical extraction first.

Move one responsibility at a time into an internal type.

Keep tests green after each extraction.

Avoid opportunistic public API cleanup, retry behavior changes, or new configuration surface.

After all extractions pass, simplify names and remove duplicated helpers only when the simplification is local and behavior-neutral.

## Completion Criteria

Phase B is complete when:

- `NetworkClient+EndpointPipeline.swift` is reduced to the public entry points and a thin delegation layer, or to a substantially smaller internal coordinator if keeping the file name is clearer for compatibility.
- Auth retry, transport retry, failure classification, logging, and decoding diagnostics have distinct internal ownership.
- Full package tests pass.
- App build-for-testing passes.
- Multi-agent implementation, spec compliance, and code quality reviews find no P0/P1/P2 issues introduced by the refactor.
