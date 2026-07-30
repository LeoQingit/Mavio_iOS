Status: ready-for-agent

# Android P1 CI/Auth/Progress Hardening Issues

## Issue 1: Preserve refresh failure generation through Android refresh client

Type: AFK

Blocked by: None

## What to build

Ensure refresh-client failures carry their `TokenRefreshFailureReportGate` into `AppAuthSessionCoordinator` cleanup so an old refresh failure cannot clear a newer login session.

## Acceptance criteria

- [ ] Refresh client auth shim forwards failure-report gate to the app coordinator.
- [ ] Regression test proves newer token survives when old refresh fails after relogin.
- [ ] Existing app-networking auth lifecycle tests remain green.

## Issue 2: Harden Android CI validator steps against shell startup bypass

Type: AFK

Blocked by: None

## What to build

Make Android validator workflow steps and validator scripts fail closed against `BASH_ENV`/startup-env self-bypass, and ensure internal Gradle probes are covered by strict dependency verification.

## Acceptance criteria

- [ ] Validator steps use hardened shell or validator rejects the workflow.
- [ ] Validator rejects unsafe env keys on validator steps.
- [ ] ci-config job wrapper validation is required before validator scripts.
- [ ] Internal Gradle probes use `--dependency-verification strict`.
- [ ] Validator tests fail before and pass after the fix.

## Issue 3: Preserve fatal/cancellation semantics in Android upload progress callbacks

Type: AFK

Blocked by: None

## What to build

Keep upload progress callback failures best-effort for ordinary exceptions while rethrowing wrapped fatal JVM errors and wrapped cancellation in both terminal progress and real upload body progress paths.

## Acceptance criteria

- [ ] Terminal upload completion progress rethrows wrapped fatal and wrapped cancellation.
- [ ] `UploadProgressRequestBody` progress rethrows wrapped fatal and wrapped cancellation.
- [ ] Ordinary progress callback exceptions remain swallowed.
- [ ] Targeted tests and Android network tests pass.
