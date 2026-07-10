Status: ready-for-human

## What to build

Harden Android network CI and Gradle dependency verification validators against local composite action bypasses and XML/metadata spoofing.

## Acceptance criteria

- [x] A workflow using a local composite action capable of rewriting `./gradlew` after validators is rejected.
- [x] Gradle dependency verification config is parsed as XML; comments cannot spoof `verify-metadata=true`.
- [x] Required components must each include artifact-level SHA-256 checksums.
- [x] Validator self-tests and real validators pass.

## Blocked by

None - can start immediately.
