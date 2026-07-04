# Android AGP 10 Compatibility Flags

Status: ready-for-human
Label: ready-for-human

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Retire the temporary Android Gradle Plugin 9.x compatibility flags and legacy variant API dependency before AGP 10 makes them hard failures.

## Context

The current Android parent build runs on Gradle 9.4.1 / AGP 9.2.1, but Gradle output warns that several compatibility properties and legacy variant APIs will be removed in AGP 10. These warnings are not blocking the current network runtime fixes, but they are an upgrade-path risk.

## Acceptance criteria

- [ ] Identify which plugin or build logic still calls legacy `applicationVariants`, `testVariants`, or `unitTestVariants`.
- [ ] Remove AGP compatibility flags that are no longer needed.
- [ ] Keep `:mavio-network:test`, `:mavio-app-networking:test`, and `:mavio-android-test-host:assembleDebug` green.
- [ ] Update Android Gradle lockfiles if dependency resolution changes.

## Blocked by

Human scheduling decision; this is broader Gradle/AGP maintenance, not a network runtime behavior fix.
