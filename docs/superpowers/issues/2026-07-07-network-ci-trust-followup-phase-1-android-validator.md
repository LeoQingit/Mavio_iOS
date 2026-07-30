Status: ready-for-agent

## What to build

Harden the Android Gradle dependency verification validator so the workflow cannot persistently poison later shell steps and required metadata markers must be real XML components, not comment text.

## Acceptance criteria

- [ ] A workflow step that synthesizes `GITHUB_ENV` / `BASH_ENV` without literal tokens is rejected.
- [ ] Required Gradle dependency component markers inside XML comments are rejected.
- [ ] Current valid Android network workflow and metadata still pass.

## Blocked by

None - can start immediately.
