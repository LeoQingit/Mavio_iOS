# Rereview Phase 4: CI Pin and Tracker Cleanup

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-runtime-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-runtime-hardening.md`

## What to build

Refresh the iOS-side Android CI pin to the current reviewed Android root and mark stale issue-tracker items so AFK agents do not pick obsolete work.

## Acceptance criteria

- [x] iOS `.github/network-ci/android-ref.txt` was refreshed for this historical phase.
- [x] Stale final-review pin notes are corrected.
- [x] Obsolete open issue files are marked complete or superseded with clear notes.
- [x] Available network CI config validators pass; requested iOS Bash validator path absence is documented.
- [x] No URL/host/path/baseURL input-defense behavior changes.

## Blocked by

None.

## Completion notes

- Updated the iOS-side Android CI pin for this historical phase; current cross-repo pins are maintained in `docs/network-review/README.md` and the phase-8 final verification issue.
- Corrected final-review phase 8 notes so historical pin hashes are not recorded as current.
- Marked stale round-2/follow-up July 4 issues as superseded or done so AFK agents do not pick obsolete work.
- Verified with iOS `ruby Scripts/validate-network-ci-config.rb` and Android `bash Scripts/validate-network-ci-config.sh`; the requested iOS `Scripts/validate-network-ci-config.sh` path is not present in this checkout.
