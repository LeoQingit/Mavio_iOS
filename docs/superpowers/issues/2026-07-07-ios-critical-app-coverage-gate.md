# iOS Critical App Coverage Gate

Status: complete

## What to build

Make the iOS app coverage gate fail when critical app networking/request files are missing from coverage, have zero executable lines, or fall below the configured minimum.

## Acceptance criteria

- [x] `Mavio.app` aggregate coverage threshold remains enforced.
- [x] Critical patterns for `Mavio/Networking/` and `Mavio/Requests/` are enforced from `xccov --json`.
- [x] Missing critical patterns fail closed.
- [x] Critical files with zero executable lines fail closed.
- [x] Validator probes cover missing, zero-line, below-threshold, and passing cases.

## Verification

- `ruby Scripts/validate-network-ci-config.rb`
- `bash -n Scripts/run-network-coverage.sh`

## Blocked by

None - can start immediately.
