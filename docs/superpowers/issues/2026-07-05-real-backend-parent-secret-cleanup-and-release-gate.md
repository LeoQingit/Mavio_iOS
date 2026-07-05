Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Make real-backend test cleanup robust when parent timeouts kill child phase traps, and ensure the release-gate workflow cannot skip device phases while reporting a successful release gate.

## Acceptance criteria

- [ ] Parent cross-platform runner can clean iOS simulator verification-code files and simulator launchctl env keys after child phase timeout/KILL.
- [ ] Parent cross-platform runner can clean Android instrumentation app-private verification-code files after child phase timeout/KILL.
- [ ] `network-real-backend.yml` no longer has a green release-gate path with device phases skipped.
- [ ] iOS CLI smoke cleanup attempts account deletion after registration even if profile verification fails, constrained to generated disposable account identifiers.
- [ ] iOS XCTest lifecycle cleanup mirrors the same safe post-registration cleanup behavior.
- [ ] `ruby Scripts/validate-network-ci-config.rb` covers the new cleanup and release-gate semantics.

## Blocked by

None - can start immediately.
