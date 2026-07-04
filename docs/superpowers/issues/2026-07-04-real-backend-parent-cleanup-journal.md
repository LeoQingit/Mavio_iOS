# Parent-Level Real Backend Cleanup Journal

Status: blocked-needs-test-infra-design

## What to build

Add parent-process cleanup for disposable real-backend accounts when a child CLI, XCTest, or instrumentation process is killed after account creation.

## Acceptance criteria

- [ ] Disposable account identity and enough cleanup credentials are journaled outside the killable child process before registration.
- [ ] Parent runner attempts cleanup after timeout or child termination.
- [ ] Cleanup logs do not expose verification codes or tokens.

## Blocked by

Test-infra design for how to safely journal cleanup credentials without increasing secret exposure.

