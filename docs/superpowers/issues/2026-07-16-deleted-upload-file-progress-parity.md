# Align deleted upload-file progress semantics

Status: completed
Type: AFK
Priority: P2

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-16-deleted-upload-file-progress-parity.md`

## Problem

When an upload file is deleted after endpoint construction but before `send`,
iOS validates existence before starting its progress reporter and returns
`fileNotFound` with no progress. Android's logical pipeline emits `0.0` before
OkHttp validates the file, so the same pre-transport failure is observable
differently across platforms.

## Decision

A file that is missing before transport starts has uploaded zero bytes but has
not started an upload. Both platforms must return file-not-found without any
progress callback and without starting transport. Keep iOS runtime behavior and
move Android file-existence preflight before logical initial progress.

## Acceptance criteria

- [x] Android missing-file send returns `NetworkError.FileNotFound`, emits no
  progress, and does not invoke transport.
- [x] iOS missing-file upload continues to return `NetworkError.fileNotFound`,
  emit no progress, and avoid URL loading.
- [x] Pre-cancelled requests retain cancellation precedence and emit no progress.
- [x] Normal uploads still begin at `0.0`; success/retry semantics are unchanged.
- [x] Both platform regressions are mandatory in their required-test gates.
- [x] Focused, required, and full local gates pass with no public API changes.

## Exclusions

- No stronger hard deadline, growing-file limit, or upload admission changes.
- No URL/host/path/baseURL input-defense expansion.
- No GitHub/remote CI changes.

## Resolution

- Android validates `UploadFile` existence after request-epoch/retry-boundary
  checks and before publishing logical progress. Module commit: `d10896b`;
  parent gitlink commit: `da83944`.
- Android RED proved the old pipeline could reach transport and emit `0.0` for
  a deleted file. A second RED source-order gate proved request activity was not
  rechecked after the suspending retry boundary; both are now required tests.
- Android verification: 704 unfiltered tests with 0 failures/errors and one
  existing skip; 83 required tests with 0 failures/errors/skips; coverage and
  `check` passed.
- iOS verification: focused missing-file XCTest, all exact required SwiftPM
  filters, and the complete 655-test SwiftPM suite passed with 0 failures.
- Two independent reviewers found no remaining in-scope P1/P2. Invalid-path
  classification was explicitly excluded as path input-defense work.
- The full iOS CI validator remains blocked only by the intentionally untouched
  GitHub Android checkout pin (`da83944` versus `d6bb3c`); Ruby/shell syntax and
  the local required-test execution proof passed.
