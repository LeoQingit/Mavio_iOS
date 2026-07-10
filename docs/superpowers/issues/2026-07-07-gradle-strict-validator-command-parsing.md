Status: ready-for-agent

## What to build

Harden Gradle strict dependency verification validators so strict mode must be on the actual executed Gradle command.

## Acceptance criteria

- [ ] Android validator rejects `--dependency-verification strict` in later echo/comment/string text.
- [ ] iOS validator checks strict dependency verification on the actual Gradle shell continuation block.
- [ ] Current hardened Gradle invocations still pass.

## Blocked by

None - can start immediately.
