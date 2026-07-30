Status: ready-for-human

## What to build

Harden the iOS network CI validator so required jobs and coverage thresholds cannot be bypassed by job-level conditions or shell startup environment injection.

## Acceptance criteria

- [x] A validator probe with job-level `if: ${{ false }}` on a required job fails.
- [x] A validator probe with workflow/job `BASH_ENV` lowering coverage thresholds fails.
- [x] Coverage collection proves the app XCTest suite actually executed before accepting xccov output.
- [x] `ruby Scripts/validate-network-ci-config.rb` passes after the fixes.

## Blocked by

None - can start immediately.
