Status: blocked-needs-human-version-governance-decision
Label: ready-for-human

## What to build

Add explicit supply-chain governance for Android Gradle plugin artifacts and the AGP/KGP/Gradle compatibility matrix.

## Acceptance criteria

- [ ] Decide whether to align versions to an officially supported matrix or accept the current working but warning-prone matrix.
- [ ] Add Gradle dependency verification metadata for buildscript/plugin classpaths if the current plugin portal surface is retained.
- [ ] CI validates dependency verification metadata before running Gradle tasks.
- [ ] The decision is documented with official compatibility references.

## Blocked by

HITL decision - version-governance choice required.

## Notes

This is intentionally not part of the runtime remediation patch. It changes Android build-toolchain governance rather than network runtime behavior, so it should be scheduled as a separate version-alignment and dependency-verification decision.
