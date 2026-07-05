# Gradle Dependency Verification Metadata

Status: complete

## What to build

Add Gradle dependency verification metadata for Android parent and network module builds so locked coordinates are also checksum-verified.

## Acceptance criteria

- [x] `gradle/verification-metadata.xml` exists for the relevant Android builds.
- [x] CI runs Gradle in strict verification mode or equivalent.
- [x] Plugin and dependency artifacts from public repositories are checksum verified.

## Completion notes

- Android parent and nested `mavio-network` builds both carry `gradle/verification-metadata.xml`.
- Android network CI runs Gradle with `--dependency-verification strict`.
- `Scripts/validate-gradle-dependency-verification.sh` and its self-tests fail closed when metadata or strict workflow invocation is missing or masked.
- Verification commands:
  - `bash Scripts/validate-gradle-dependency-verification.sh`
  - `bash Scripts/validate-gradle-dependency-verification-tests.sh`

## Blocked by

None.
