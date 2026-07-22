# Add interactive swipe-back RED harness

Status: ready-for-agent

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Create a deterministic UI interaction seam that fails on the reported behavior before production swipe-back code changes.

## Scope

- Add an XCUITest target and a debug-only navigation fixture with a three-level `NavigationStack`.
- Expose route depth and completed-pop count through accessibility identifiers.
- Drive the real leading-edge gesture with `XCUICoordinate`.
- Preserve unrelated changes already present in `Mavio.xcodeproj/project.pbxproj`.

## TDD slices

1. Short leading-edge drag to about 20% width: assert depth remains 3 and completed-pop count remains 0. Run it and capture the expected RED result against the current implementation.
2. Committed leading-edge drag to about 75% width: assert depth becomes 2 and completed-pop count becomes 1.
3. Root, vertical, and non-edge drags: assert no pop.

Do not change `Mavio/App/InteractiveSwipeBack.swift` in this ticket.

## Verification

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests
```

## Acceptance criteria

- The short-drag test drives the real app gesture path and fails for the reported immediate-pop symptom.
- Failure is deterministic across three focused runs.
- The fixture exists only in DEBUG/test launches and cannot affect production startup.
- No production swipe-back behavior is changed.

