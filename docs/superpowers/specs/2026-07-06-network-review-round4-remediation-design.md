# Network Review Round 4 Remediation Design

## Status

Approved for implementation on 2026-07-06.

## Goal

Close the actionable non-deferred findings from the latest multi-agent review of the iOS and Android network frameworks while preserving the explicit deferral of URL, host, path, and base URL input-defense hardening.

## Scope

This remediation covers:

- Real-backend release-gate privacy and fail-closed behavior.
- iOS app-created `ManagedURLSession` ownership parity with Android close semantics.
- Standalone Android `mavio-network` test-support gating.
- Upload progress contract coverage for the initial `0.0` event.
- Review documentation and local issue tracker metadata drift.
- Final verification, pin refresh, and read-only multi-agent review.

This remediation does not cover:

- `UploadURLValidator` double-encoded control-character checks.
- Upload URL explicit non-443 port rejection.
- Any other URL, host, path, or base URL input-defense hardening.

## Design

### Real-Backend Release Gate

Release-gate runs must never depend on local default verification credentials. When `MAVIO_RELEASE_GATE=1`, both platforms require an explicit verification code through either a raw environment value or a file path. `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1` remains available only for local non-release runs.

Android logcat diagnostics collected by the iOS cross-platform runner must pass through the same redaction layer as command output before being written to artifacts. The redaction set must include verification codes, real-backend base URLs, Bearer tokens, and disposable email-like values.

### iOS Session Ownership

The core iOS `NetworkClient` already exposes `NetworkClientSessionOwnership`. App factory clients must use that API correctly:

- Sessions created inside app `MavioAPIClient.Dependencies` are owned by the resulting client.
- Caller-supplied `ManagedURLSession` values remain borrowed unless explicitly marked otherwise by the app wiring.
- Closing an app-created client invalidates its app-created session and rejects future sends.
- Closing a borrowed-session client rejects future sends but does not invalidate the caller-supplied session.

This preserves the core API contract and aligns the app default lifecycle with Android's owner close behavior.

### Standalone Android Network Gate

The standalone `mavio-network` repository may keep local developer convenience when the sibling `mavio-real-backend-test-support` module is absent, but CI and release-gate modes must fail closed. A missing support module must be a hard failure when a strict environment variable is set by CI or release validation.

The parent Android repository remains the primary integrated CI path; standalone behavior must still be self-protecting so direct `mavio-network` checkouts cannot silently skip support-backed tests in CI.

### Upload Progress Contract

The shared upload-progress fixture currently implies an initial `0.0` progress event. Android verifies this through the real `UploadProgressRequestBody`; iOS verifies it through a fake transport path. The remediation must choose one explicit contract:

- Preferred: iOS production upload wrapping emits an initial `0.0` before transport callbacks, and a production-path test proves it.
- Fallback: the shared fixture stops promising initial `0.0`, and Android's extra event is documented as a platform difference.

The preferred path is selected unless implementation evidence shows it conflicts with URLSession semantics.

### Documentation And Tracker Metadata

Current review docs must not list completed owned-session API work as deferred. The README should distinguish:

- Completed core `NetworkClient.close()` / ownership API.
- Still out-of-scope app-level global shared-client teardown, if any.

Completed local issues must include `Status: complete`. Non-canonical metadata such as `Label: done`, `Status: completed`, and `Label: backlog-hitl` should be normalized to the local issue tracker vocabulary.

The cross-repo pin policy must state that pin-only and docs-only commits are not chased recursively unless they affect runtime behavior, fixtures, or CI enforcement.

## Verification

Each phase must use TDD where implementation changes are involved:

- Add failing behavior tests or validator probes first.
- Implement the narrowest production change.
- Run focused tests, then relevant package validators.
- Use read-only subagent review after implementation phases.

Final verification must include:

- iOS `Packages/MavioNetwork` tests.
- iOS backend smoke tests.
- iOS network CI validator.
- Android `mavio-network` and `mavio-app-networking` tests.
- Android network CI validator.
- Standalone `mavio-network` strict-mode gate probe.
- Multi-agent read-only review for runtime, parity, CI, docs, and security/privacy.
