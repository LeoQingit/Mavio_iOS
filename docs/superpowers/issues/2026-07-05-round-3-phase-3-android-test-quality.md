# Round 3 Phase 3: Android Test Quality Hardening

Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Convert Android upload replay guard coverage from source-shape auditing to behavior testing, and make close/drain race tests fail deterministically instead of relying on unbounded waits.

## Acceptance criteria

- [x] Non-replay upload-file behavior test proves transport receives the caller's original file path.
- [x] Close/drain race tests use bounded waits for future/drain completion.
- [x] Focused Android network and app-networking tests pass.
- [x] No production runtime behavior changes are introduced by this phase.

## Blocked by

None - can start immediately.

## Completion notes

- Replaced the upload replay guard source-shape test with behavior coverage for a non-replay `NetworkTask.UploadFile`.
- The new upload test asserts the transport receives the caller's original file path for `EndpointReplayPolicy.Never`, proving no private replay snapshot path is substituted.
- Bounded app auth close/drain race completions with explicit one-second future helpers and coroutine `withTimeout` drains.
- This phase changed Android tests and tracker metadata only; no production runtime files were modified.

## Verification

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests '*NetworkPipelineTest.non replay upload file sends original file path without snapshot'
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest.close and drain waits for commit that already entered coordinator' --tests '*AppAuthSessionCoordinatorTest.plain close during close and drain does not abandon entered commit'
```

- Both focused Android commands completed with `BUILD SUCCESSFUL`.
