# Android Endpoint Pipeline Helper Reuse Design

## Context

The Android endpoint pipeline still allocates several stateless helpers repeatedly:

- `eventRecorder` and `requestPreparer` are computed properties that create a new object on each access.
- `TransportRetryPolicy()` is constructed at each retry decision call site.
- `EndpointFailureClassifier()` is constructed at failure-classification call sites.

The behavior is correct, but this adds avoidable per-request allocation churn in a hot pipeline.

## Decision

Reuse these helpers as stable private properties owned by `EndpointPipeline`.

This is an internal refactor only. It must not change public APIs, retry decisions, failure classification, auth behavior, logging behavior, URL/host/path/baseURL validation, or Android/iOS parity contracts.

## Acceptance Criteria

- `EndpointPipeline` holds stable private helper instances for event recording, request preparation, retry policy, and failure classification.
- Production behavior remains unchanged.
- A regression test or source guard prevents reintroducing computed helper properties or repeated helper constructor calls in `EndpointPipeline`.
- Focused and full Android `:mavio-network:test` pass.
- No iOS code is changed.
