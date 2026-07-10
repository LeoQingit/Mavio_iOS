# Network Review Remediation Batch 12 Design

## Goal

Close the latest P1/P2 review findings while preserving the auth policy decisions already made by the owner.

## Scope

In scope:

- CI trust-root files and validators for fixture parity and submodule checkout safety.
- iOS upload replay snapshot cleanup lifetime.
- iOS cancellation behavior around missing-token refresh-failure reporting.
- Android terminal 401 invalidation ordering and cleanup error preservation.
- Android app invalidation callback execution outside non-cancellable cleanup.
- JVM ABI hiding for testing-only Android app networking APIs.

Out of scope:

- URL, host, path, and baseURL input-defense work.
- Gemini memory-backed upload hard caps.
- Changing non-replay first-401 session repair semantics.
- Changing cancellation-winning terminal auth semantics.

## Design

CI hardening stays conservative and source-controlled. CODEOWNERS and validators must cover fixture manifests, fixture directories, `.gitmodules`, and network CI scripts. Workflow assertions should inspect actual run steps instead of accepting arbitrary comments or unrelated strings.

iOS upload replay snapshots get an in-process active lease. Cleanup may continue deleting old marked snapshot directories, but it must skip directories currently held by the process. The public upload task API does not change.

iOS auth cancellation checks are moved before missing-token failure reporting mutates session state. If a caller cancels while the missing-token report hook is paused, the result is cancellation and durable login-required remains unchanged.

Android terminal 401 handling must notify auth invalidation before body-limit enforcement can throw. If cleanup fails and body-limit then throws, cleanup failure is attached as suppressed evidence. App-level invalidation notification is moved out of the `NonCancellable` cleanup section so session state cleanup remains bounded and caller cancellation can win after state is safe.

Android testing-only app networking hooks remain source-compatible for Kotlin tests but are hidden from Java callers with JVM ABI annotations where possible. If `javap` proves a symbol remains visible, the next step is moving it to a test fixture/source-set boundary.

## Testing

Use one red-green slice per finding:

- Shell validator tests for CODEOWNERS/trust-root and workflow command parsing.
- Swift package/app tests for active snapshot cleanup and cancellation-before-report.
- Android JVM tests for terminal 401 ordering, suppressed cleanup failures, and invalidation callback suspension.
- `javap` or Java compile probes for JVM ABI hiding.

## Risks

The branch-protection model for `MavioNetworkAndroid` remains policy-dependent. This batch avoids making that repository permanently required unless its standalone workflow/check model is explicitly enforceable.
