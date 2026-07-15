# Remove Android API 34 Path.of calls from production code

Status: ready-for-agent
Type: AFK
Priority: P1

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-path-of-api-compatibility.md`

## Problem

The Android project declares minSdk 26 but production sources call
`java.nio.file.Path.of`, an Android API 34 method. Core-library desugaring is not
configured, and release bytecode retains the static call. On API 26 through 33,
generic file upload, upload replay snapshots, Gemini file upload, or real-backend
test-support file loading can therefore fail with `NoSuchMethodError`.

Host JVM tests cannot expose this because the local JDK implements `Path.of`.

## Decision

Replace all five production `Path.of` calls with `java.nio.file.Paths.get`,
which is available at the project's minSdk. Add a production-source guard over
all three affected modules so host tests fail if `Path.of` returns to
`src/main`. Do not add desugaring, wrappers, or public API.

## Acceptance criteria

- [ ] A test-only source guard REDs on the five current production calls.
- [ ] `mavio-network`, `mavio-app-networking`, and
  `mavio-real-backend-test-support` contain no `Path.of` in `src/main`.
- [ ] Existing file-not-found, invalid-path, snapshot, and upload behavior is
  unchanged; focused tests pass.
- [ ] The compatibility guard is included in the required Android runtime gate
  and its exact mirror.
- [ ] Nested and parent tests, release assembly, and independent reviews pass.

## Exclusions

- Host-only test-source `Path.of` calls need not be mechanically rewritten.
- No minSdk change, core-library desugaring, path validation change, or public
  abstraction.
- No iOS change; this is an Android platform API compatibility defect.

