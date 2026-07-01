# Android Endpoint Pipeline Helper Reuse

Status: complete
Label: complete

## Parent

2026-06-30 multi-agent strict network review, Android M5/L1.

## What to build

Reduce avoidable helper allocation churn in Android `EndpointPipeline` by reusing stateless helper instances.

## Acceptance criteria

- [x] `EndpointPipeline` uses stable private helper instances for `NetworkEventRecorder`.
- [x] `EndpointPipeline` uses stable private helper instances for `EndpointRequestPreparer`.
- [x] `EndpointPipeline` uses stable private helper instances for `TransportRetryPolicy`.
- [x] `EndpointPipeline` uses stable private helper instances for `EndpointFailureClassifier`.
- [x] A regression guard prevents reintroducing computed helper properties or repeated helper constructor calls.
- [x] No runtime behavior or public API changes are introduced.
- [x] Android `:mavio-network:test` passes.

## Design

`docs/superpowers/specs/2026-07-01-android-endpoint-pipeline-helper-reuse-design.md`

## Blocked by

None - can start immediately.

## Completion notes

- Converted Android `EndpointPipeline` helper construction to stable private fields.
- Added a source-shape regression guard in `NetworkPipelineTest`.
- Kept the change internal-only: no public API, destination, URL, header policy, CI, or platform behavior changes.
- Subagent review found no P1/P2 issues; the P3 regex guard concern was addressed by narrowing the getter matcher.

## Verification

- RED: focused `endpoint pipeline reuses stateless helpers` test failed before the refactor.
- GREEN: focused `endpoint pipeline reuses stateless helpers` test passed after the refactor.
- GREEN: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`
