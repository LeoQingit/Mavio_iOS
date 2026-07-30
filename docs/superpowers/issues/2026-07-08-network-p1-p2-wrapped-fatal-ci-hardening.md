Status: ready-for-agent

# Network P1/P2 Wrapped Fatal And CI Hardening

## What to build

Close the latest accepted P1/P2 review findings without expanding scope into URL/baseURL input defense, Gemini memory hard caps, or Android remote GitHub configuration.

## Acceptance criteria

- [ ] Android wrapped fatal `Error` values escape from reactive 401, proactive auth, transport adapter, manual refresh, and discard cleanup paths.
- [ ] Android discard cleanup never suppresses or records wrapped fatal errors as recoverable drain failures.
- [ ] iOS runner scripts verify Android Gradle wrapper state immediately before runner-controlled Android `./gradlew` calls.
- [ ] iOS CI validator rejects runner mutation of Android Gradle wrapper, dependency verification metadata, and lockfiles.
- [ ] Targeted tests fail before implementation and pass after implementation.
- [ ] Relevant Android/iOS regression tests and static diff checks pass.

## Blocked by

None - can start immediately.
