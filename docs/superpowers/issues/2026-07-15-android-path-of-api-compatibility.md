# Remove Android API 34 Path.of calls from production code

Status: complete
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

- [x] A test-only source guard REDs on the five current production calls.
- [x] `mavio-network`, `mavio-app-networking`, and
  `mavio-real-backend-test-support` contain no `Path.of` in `src/main`.
- [x] Existing file-not-found, invalid-path, snapshot, and upload behavior is
  unchanged; focused tests pass.
- [x] The compatibility guard is included in the required Android runtime gate
  and its exact mirror.
- [x] Nested and parent tests, release assembly, and independent reviews pass.

## Exclusions

- Host-only test-source `Path.of` calls need not be mechanically rewritten.
- No minSdk change, core-library desugaring, path validation change, or public
  abstraction.
- No iOS change; this is an Android platform API compatibility defect.

## Evidence

- Android SDK API metadata records both `Paths` and `Paths.get` at API 26 and
  both `Path.of` overloads at API 34.
- Test-only RED reported all five production sites across generic upload, replay
  snapshot root/fingerprint, Gemini upload, and real-backend test support.
- The final guard scans all present parent production modules, remains usable in
  a standalone nested checkout, and has a synthetic matcher test for spaced,
  multiline, fully qualified, aliased, and imported spellings.
- Production source and compiled-jar inspection found zero `Path.of`; the five
  affected calls resolve to `Paths.get`.
- Final gates: required 75/75, nested `check` GREEN, parent network 678 with one
  external assumption skip, app networking 241/241, and release assembly 45
  tasks GREEN.
- Independent API/runtime and strengthened test-quality reviews returned
  `0 Critical / 0 Important / 0 Minor` after the two guard findings were fixed.
- Commits: nested `2b970bf`; Android parent `3892acc`.
- Report: `.superpowers/sdd/2026-07-15-android-path-of-api-compatibility-report.md`.
