# Android Network Gradle Workspace

Status: ready-for-agent

## What to build

Initialize the sibling Android workspace as an independent Gradle project with a pure Kotlin/JVM core network module and a Kotlin/JVM app glue module. The workspace must be able to run smoke tests through the Gradle wrapper and document any local JDK/Gradle prerequisite needed before the wrapper exists.

## Acceptance criteria

- [ ] The Android workspace has a Gradle Kotlin DSL root project with `:mavio-network` and `:mavio-app-networking`.
- [ ] The core module is configured as Kotlin/JVM and does not require Android framework APIs.
- [ ] The app glue module depends on the core module.
- [ ] Both modules have passing smoke tests.
- [ ] The Gradle wrapper is generated and `./gradlew test` succeeds after JDK 17 is available.
- [ ] The Android workspace is initialized as a git repository with the baseline project committed.

## Blocked by

None - can start immediately.
