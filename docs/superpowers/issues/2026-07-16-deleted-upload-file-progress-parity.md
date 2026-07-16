# Align deleted upload-file progress semantics

Status: in-progress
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

- [ ] Android missing-file send returns `NetworkError.FileNotFound`, emits no
  progress, and does not invoke transport.
- [ ] iOS missing-file upload continues to return `NetworkError.fileNotFound`,
  emit no progress, and avoid URL loading.
- [ ] Pre-cancelled requests retain cancellation precedence and emit no progress.
- [ ] Normal uploads still begin at `0.0`; success/retry semantics are unchanged.
- [ ] Both platform regressions are mandatory in their required-test gates.
- [ ] Focused, required, and full local gates pass with no public API changes.

## Exclusions

- No stronger hard deadline, growing-file limit, or upload admission changes.
- No URL/host/path/baseURL input-defense expansion.
- No GitHub/remote CI changes.
