# Network P1 Remediation Design

Date: 2026-07-07
Status: Approved for implementation planning

## Scope

This design covers the P1 and P1-risk findings confirmed by the July 7 multi-agent review of the iOS and Android network stacks. It intentionally excludes URL, host, path, and baseURL input-defense work.

The goal is to keep iOS and Android runtime behavior aligned while closing production risks around lifecycle races, session invalidation, CI false greens, critical coverage gates, and replay-safe upload resource usage.

## Decisions

### 1. Token refresh helper must not return after client close

Both platforms currently check client openness before awaiting the auth session, but can return a token if `NetworkClient.close()` wins while the auth session is suspended.

Design:

- iOS `NetworkClient.refreshTokenIfNeeded()` rechecks `ensureOpen()` after `authSession.accessToken(policy: .reuseIfValid)` returns and before returning the access token.
- Android `NetworkClient.refreshTokenIfNeeded()` rechecks `ensureOpen()` after `session.accessToken(AuthTokenRefreshPolicy.ReuseIfValid)` returns and before returning the access token.
- If close wins, callers receive the existing closed-client failure semantics rather than a token.
- Tests use a blocking borrowed auth session to prove close during the await cannot return a credential.

### 2. Commit-started token refresh must survive close

The intended lifecycle contract is: close before commit authorization cancels or discards the refresh; close after commit authorization has been registered must allow that commit to finish. The commit-started boundary for this remediation is the point where the low-level flight has registered an authorization that the app/session layer can validate for the specific refresh commit.

Design:

- Preserve the distinction between "pre-commit" and "commit-started".
- Once a refresh flight has registered commit authorization, that specific commit is allowed through close gates.
- Close-before-commit remains cancelable and must still discard loaded staged sessions.
- iOS and Android use the same semantic boundary even if implementation mechanisms differ.
- Tests create a deterministic window after commit authorization is registered and before app-layer commit entry, call close, release the gate, and assert the staged token commits. The window before authorization registration is treated as pre-commit and may be canceled by close.

### 3. Session invalidation must have a production owner signal

Terminal refresh failure clears auth state, but `setLoginVC()` is currently a no-op placeholder on both platforms. Network code should not directly navigate UI, but it must emit a testable signal that the app can own.

Design:

- Replace the placeholder-only behavior with a session invalidation handler or signal on both platforms.
- The default handler may be no-op for tests or incomplete app wiring, but production wiring can inject an owner that transitions to login or updates app auth state.
- Refresh terminal failure that actually clears a session must emit the signal once.
- Close after the failure path starts must not emit a stale signal.
- Overlapping terminal failures should coalesce rather than emit duplicate invalidation events for the same clear.

### 4. CI validator must reject no-op critical steps

The iOS CI validator accepts critical workflow steps that have been replaced with `run: true` because some calls only assert that a step exists and is not skipped.

Design:

- `Run Android JVM network tests` in `.github/workflows/network-unit.yml` must exactly run `Scripts/run-network-unit-tests.sh`.
- `Run synchronized real backend tests` in `.github/workflows/network-real-backend.yml` must exactly run `Scripts/run-cross-platform-network-tests.sh`.
- `Scripts/validate-network-ci-config.rb` must pass expected commands into the existing required-run gate helper.
- Validator tests must prove replacing either step with `true` fails.

### 5. Remote branch protection must be verifiable

Both remote `main` branches were observed as unprotected. Code changes alone cannot guarantee GitHub enforcement, but the repo should provide a fail-fast verification path and documented required checks.

Design:

- Add or extend a read-only verification script that checks branch protection for `LeoQingit/Mavio_iOS/main` and `LeoQingit/Mavio_Android/main`.
- The script must report missing protection and missing required network checks clearly.
- Document the required checks and the GitHub settings needed to enforce them.
- If available credentials allow setting protection, implementation may apply it through `gh api`; otherwise the script and documentation remain the durable artifact.

### 6. Android critical coverage gate must not aggregate away risky classes

The Android Jacoco critical coverage gate currently uses bundle-level rules, allowing individual critical classes to fall below expected coverage while the aggregate still passes.

Design:

- `mavio-network` critical line and branch coverage must be enforced per critical class.
- If Jacoco class-rule include semantics are insufficient, add a small XML-parsing verification task that checks named critical classes directly.
- `mavio-app-networking` should add focused per-class line gates for critical app glue classes, avoiding DTO and callback noise.
- Negative verification must prove a class threshold above the current coverage fails, then the normal threshold passes.

### 7. Replay-safe upload snapshots need an in-flight disk budget

Replay-safe file upload currently snapshots upload files before the first attempt. There is a per-file cap, but no process-wide in-flight snapshot budget, so concurrent large uploads can multiply temp disk usage.

Design:

- Keep replay-safe file upload semantics.
- Keep the existing 2 GiB per-file snapshot cap.
- Add a process-wide in-flight snapshot byte budget with a default of 2 GiB on both platforms.
- Snapshot reservation happens before copying and is released on success, failure, cancellation, and cleanup.
- If the budget would be exceeded, fail fast with an explicit upload replay snapshot budget error.
- Non-replay-safe uploads do not reserve budget.
- Tests cover concurrent budget rejection and budget release after cancellation or failure.

### 8. Memory-backed upload remains documented small-payload API

The Gemini `Data` / `ByteArray` upload overloads can retain large payloads in memory. The approved decision is not to add a hard cap in this pass.

Design:

- Do not add a global `NetworkTask.UploadData` limit.
- Do not add a Gemini memory-backed hard cap in this batch.
- Keep and strengthen documentation that memory-backed upload overloads are for small payloads and that large files should use file-backed overloads.
- Add or update tests/docs to make the file-backed recommendation explicit.
- If production telemetry later shows memory pressure, revisit an endpoint-level cap as a separate decision.

## Testing Strategy

Implementation must use TDD for behavior changes:

- Write failing tests for each lifecycle race before changing production code.
- Write negative validator tests before tightening CI validation.
- Write coverage-gate negative checks or targeted verification before changing Gradle coverage rules.
- Write upload-budget tests before implementing budget accounting.

Cross-platform parity tests do not need identical implementation internals, but observable semantics must match for the lifecycle and upload-budget behaviors.

## Out of Scope

- URL, host, path, and baseURL input-defense changes.
- Direct UI navigation from the network framework.
- Global limits on `NetworkTask.UploadData`.
- Reworking public endpoint APIs beyond the minimal errors or handler hooks needed for these fixes.
