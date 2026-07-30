# Add interactive swipe-back RED harness

Status: complete

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Create a deterministic UI interaction seam that fails against the current swipe-back bridge before production swipe-back code changes.

## Scope

- Add an XCUITest target and a debug-only navigation fixture with a three-level `NavigationStack`.
- Expose route depth and completed-pop count through accessibility identifiers.
- Drive the real leading-edge gesture with `XCUICoordinate`.
- Preserve unrelated changes already present in `Mavio.xcodeproj/project.pbxproj`.

## TDD slices

1. Short leading-edge drag to about 20% width: assert depth remains 3 and completed-pop count remains 0 as the cancellation baseline.
2. Committed leading-edge drag to about 75% width: assert depth becomes 2 and completed-pop count becomes 1. Capture this as the RED result against the current implementation.
3. Root, vertical, and non-edge drags: assert no pop.

Do not change `Mavio/App/InteractiveSwipeBack.swift` in this ticket.

## Verification

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests
```

## Acceptance criteria

- The short-drag test drives the real app gesture path and retains depth 3 with no completed pop.
- The committed-drag test drives that same hidden-navigation-bar path and fails because the current bridge leaves depth at 3 with no completed pop.
- The committed-drag failure is deterministic across three focused runs.
- As a diagnostic control, the same committed coordinate drag pops exactly once when the fixture's navigation bar is temporarily left visible, demonstrating that the synthetic gesture itself is valid.
- The fixture exists only in DEBUG/test launches and cannot affect production startup.
- No production swipe-back behavior is changed.

## RED diagnosis

On iPhone 17 Pro / iOS 26.5 Simulator, the current bridge presents a different observable symptom from the reported device behavior: with the navigation bar hidden, even a committed 75% leading-edge drag does not begin a pop. Temporarily leaving the system navigation bar visible makes the identical probe pass. This still isolates the same contract failure: the bridge does not reliably restore the native interactive-pop path when the app hides the navigation bar.

Three repeated hidden-bar runs produced the same assertion failure: route depth remained 3 instead of becoming 2. The 20% short drag, root drag, vertical drag, and non-edge horizontal drag all retained their initial depth and completed-pop count.

## Review

Spec review found no missing requirements, scope creep, or incorrect behavior. Code-quality review found two low-risk test readability issues; repeated state assertions were consolidated and the one-use wait wrapper was inlined before this ticket was closed.
