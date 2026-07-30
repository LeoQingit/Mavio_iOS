Status: complete
Labels: bug, hardening, network, parity, tdd

# Network Red-Team Remediation Batch 5

## What to build

Fix the latest multi-agent review findings across the dual-platform network/auth runtime and CI/test gates. Preserve the accepted rule that protected endpoints with no current token enter login-required, but make that path generation-bound and idempotent.

Do not address deferred URL/host/path/baseURL input-defense work in this batch.

## Acceptance criteria

- [x] Android workflow validator rejects duplicate allowlisted step names and validates exact ordered workflow shape.
- [x] Android shared production configuration exposes an app-facing session invalidation handler.
- [x] Android ordinary current-token no-token path is generation-bound like iOS.
- [x] Repeated no-token protected requests are idempotent and do not repeatedly advance session generations or emit duplicate invalidation.
- [x] Terminal protected 401 at retry/replay budget exhaustion reports auth failure or is explicitly contracted with tests.
- [x] iOS refresh cancellation-after-failure and commit-started waiter cancellation preserve intended failure/cancellation reporting semantics.
- [x] Android and iOS CI CODEOWNERS validation parses real owned rules, not comments, spoofed text, or ownerless rules.
- [x] Android local iOS fixture validation rejects dirty fixture files.
- [x] Android core critical network tests have an exact required-test execution gate.
- [x] SourceContractAudit catches Kotlin modifier/annotation shapes for raw transport API exposure.
- [x] Android upload replay snapshot cleanup cannot leak stale current-process snapshots indefinitely.
- [x] Android contract/docs and batch-4 status accurately describe protected no-token semantics and residual work.
- [x] Focused tests pass for every changed behavior.

## Blocked by

None for local source changes. Remote GitHub branch protection remains a human repository setting unless a verifier can be added and run with suitable credentials.
