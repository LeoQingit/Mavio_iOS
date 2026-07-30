# Network Review Follow-Up Remediation Design

## Context

The latest multi-agent review found a small set of runtime and governance gaps after the dual iOS/Android network framework hardening pass. This design intentionally excludes URL, host, path, and baseURL input-defense work because that category is deferred while the runtime behavior and iOS/Android parity work is being stabilized.

## Goals

- Preserve backend error summaries when iOS real URLSession collection caps a large response body.
- Make real-backend test phase timeouts leave enough room for child cleanup and secret/device teardown.
- Ensure Android strict external contract fixture settings reach Gradle test workers.
- Tighten auth refresh lifecycle and retry/fatal-close semantics where changes are locally safe.
- Record public API and repository-governance decisions as explicit issues instead of treating them as silent code fixes.
- Re-run targeted tests and use subagent review to check the final diff.

## Approach

### A. Runtime Fixes First

The first implementation slice fixes behavior observable in production runtime paths. iOS should decode backend summaries from the collected body using both retained bytes and the observed original byte count. If the body was truncated by the diagnostic cap, the decoder must not rely solely on `retainedData.count`, because retained bytes are intentionally bounded.

### B. CI And Script Guardrails

Script fixes should keep the current fail-closed behavior for missing secrets and broken configuration, but avoid using an outer timeout so tight that it kills the child process before cleanup can complete. Android Gradle strict fixture enforcement must be forwarded into test workers so a local or CI `-Dmavio.requireExternalContractFixtures=true` invocation means the same thing at the actual test seam.

### C. Auth Lifecycle Boundaries

Low-risk auth fixes can land immediately: fatal Android close failures must not be swallowed by a broad `runCatching`, and both platforms should have explicit tracking for refresh retries on sensitive token-rotation endpoints. Public API reshaping, including raw transport execution visibility and fully symmetric auth close contracts, remains a HITL/API-design issue unless the code already exposes a narrow safe seam.

### D. Documentation And Issues

Every finding is represented as an issue with acceptance criteria. Issues that require repository permissions, GitHub branch protection, or public API policy decisions are marked HITL rather than patched indirectly.

## Non-Goals

- Do not repair URL/host/path/baseURL validation issues in this pass.
- Do not make breaking public API changes without an explicit API decision.
- Do not claim GitHub branch protection or remote CI enforcement is fixed from local code alone.

## Verification

- iOS package tests for backend error classification and network pipeline behavior.
- Android Gradle tests for fixture forwarding and auth close behavior.
- Shell validation for real-backend timeout script and CI config.
- Final multi-agent review of the resulting diff across runtime behavior, parity, CI, and code quality.
