# Android Network Contract Hardening

Status: ready-for-agent

## What to build

Expand the Android contract test matrix against the current iOS network test behavior, audit public API exposure, document intentional platform differences, and run the final full verification. This slice is the completion gate for the first Android network framework port.

## Acceptance criteria

- [ ] Android tests cover the current iOS network test groups at the behavior-contract level.
- [ ] Public API surface tests fail if raw request transport execution becomes publicly reachable.
- [ ] Core module tests fail if Android framework dependencies are imported into the pure Kotlin/JVM core module.
- [ ] Contract documentation lists intentional matches and platform differences.
- [ ] `./gradlew test` passes from the Android workspace.
- [ ] Final strict multi-agent review is completed with no unresolved blocker findings.
- [ ] The Android workspace git status is clean after task commits.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-app-glue-gcs-gemini.md`
