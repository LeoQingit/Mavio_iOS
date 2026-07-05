Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Reduce brittle source-string test guardrails and timing flake risk in the network tests while retaining behavior coverage.

## Acceptance criteria

- [x] iOS raw async-bytes cancellation guard is behavior-based if feasible, or explicitly documented as the narrow fallback invariant.
- [x] Android retry budget source audit is replaced or reduced when behavior tests cover the invariant.
- [x] Android response-body cancellation test no longer depends on a brittle source audit of another test body.
- [x] Logger source-string assertions are removed or retained only where no observable behavior seam exists.
- [x] Focused iOS and Android network tests pass.
- [x] Test-quality reviewer approves.

## Completion notes

- iOS raw async-bytes guard remains as a narrow fallback invariant: `testRawURLSessionDataResponseCancelsTaskBeforeLocalBodyLimitEarlyExits` checks only that raw `URLSession.bytes(for:)` early-exit branches cancel the underlying task. Previous behavioral probes were not stable enough because Foundation may close the byte stream without exposing an explicit cancellation oracle.
- Android network commit removes brittle source-string audits for retry-budget implementation shape and for another test body's synchronization details.
- Retry-budget behavior remains covered by policy and pipeline tests that assert equality-budget `DoNotRetry`, no sleeper call, and no extra request.
- Response-body cancellation remains covered by `OkHttpTransportTest.canceling during response body collection stops collection`, which uses explicit `CompletableDeferred` gates and asserts cancellation, body close, incomplete read, and no terminal progress.
- Verified iOS with:
  `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testRawURLSessionDataResponseCancelsTaskBeforeLocalBodyLimitEarlyExits'`.
- Verified Android with focused `NetworkPipelineTest`, `OkHttpTransportTest.canceling during response body collection stops collection`, and `SourceContractAuditTest`.
- Test-quality reviewer reported no findings.

## Blocked by

- `2026-07-05-agent-review-phase-5-security-and-cancellation-mediums.md`
