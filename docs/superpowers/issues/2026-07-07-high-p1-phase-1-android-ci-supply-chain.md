Status: ready-for-agent

## What to build

Harden Android network CI supply-chain checks so pinned action refs must come from trusted action repositories, Gradle invocations cannot hide behind tab-separated shell syntax, and dependency verification metadata cannot opt out through Gradle trust rules.

## Acceptance criteria

- [ ] Unknown action repositories are rejected even when pinned to a 40-character SHA.
- [ ] Tab-separated unapproved `./gradlew` commands are rejected.
- [ ] `trusted-artifacts` and `trust` metadata elements are rejected.
- [ ] Existing valid Android network CI workflow still passes validation.

## Blocked by

None - can start immediately.
