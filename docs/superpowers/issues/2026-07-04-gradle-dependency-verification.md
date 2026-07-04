# Gradle Dependency Verification Metadata

Status: blocked-needs-build-governance-decision

## What to build

Add Gradle dependency verification metadata for Android parent and network module builds so locked coordinates are also checksum-verified.

## Acceptance criteria

- [ ] `gradle/verification-metadata.xml` exists for the relevant Android builds.
- [ ] CI runs Gradle in strict verification mode or equivalent.
- [ ] Plugin and dependency artifacts from public repositories are checksum verified.

## Blocked by

Build governance decision for metadata ownership, update workflow, and allowed key/checksum policy.

