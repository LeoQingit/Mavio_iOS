Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Make real-backend test cleanup robust when parent timeouts kill child phase traps, and ensure the release-gate workflow cannot skip device phases while reporting a successful release gate.

## Acceptance criteria

- [x] Parent cross-platform runner can clean iOS simulator verification-code files and simulator launchctl env keys after child phase timeout/KILL.
- [x] Parent cross-platform runner can clean Android instrumentation app-private verification-code files after child phase timeout/KILL.
- [x] `network-real-backend.yml` no longer has a green release-gate path with device phases skipped.
- [x] iOS CLI smoke cleanup attempts account deletion after registration even if profile verification fails, constrained to generated disposable account identifiers.
- [x] iOS XCTest lifecycle cleanup mirrors the same safe post-registration cleanup behavior.
- [x] `ruby Scripts/validate-network-ci-config.rb` covers the new cleanup and release-gate semantics.

## Completion notes

- Parent cross-platform runner now consumes child cleanup markers for iOS simulator secret files/env keys and Android instrumentation secret files.
- The real-backend workflow release path no longer exposes or sets a device-skip input.
- Smoke and XCTest cleanup now attempt safe generated-account cleanup after post-registration failures.
- Validator and focused smoke/XCTest/backend-smoke tests covered the changed behavior during the July 5 remediation run.

## Blocked by

None - can start immediately.
