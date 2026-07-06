# HITL Standalone Android Network CI

Status: ready-for-human
Label: ready-for-human

## What to decide

Decide whether the standalone `MavioNetworkAndroid` repository accepts direct pull requests or pushes. If it does, it needs its own CI entry point that does not rely on the parent Android app repository.

## Acceptance criteria

- [ ] Repository owners decide whether direct standalone changes remain allowed.
- [ ] If direct changes remain allowed, the standalone repository runs Gradle unit tests, dependency verification, fixture checks, and CI config validation on every pull request.
- [ ] If direct changes are not allowed, repository policy documents that changes must flow through the parent Android app repository.
- [ ] The chosen policy is reflected in branch/ruleset settings.

## Blocked by

Human repository governance decision.

