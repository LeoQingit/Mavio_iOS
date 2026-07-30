Status: ready-for-agent

## What to build

Harden iOS network CI validation so required validator and Android checkout steps cannot be no-oped, conditionally skipped, or bypassed through persistent environment mutation and failure-masked Gradle commands.

## Acceptance criteria

- [ ] Required validator steps must execute the exact validator command.
- [ ] Required Android checkout steps must not be conditional.
- [ ] Protected workflows reject language-level persistent env mutation before gates.
- [ ] Failure-masked Android Gradle commands are rejected.

## Blocked by

None - can start immediately.
