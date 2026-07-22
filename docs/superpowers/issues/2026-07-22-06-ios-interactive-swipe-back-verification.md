# Verify interactive swipe-back across app navigation stacks

Status: ready-for-agent

Depends on: `docs/superpowers/issues/2026-07-22-05-ios-native-interactive-swipe-back-adapter.md`

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Verify the corrected native gesture across Authentication, Home, and Profile and review the completed change against the approved specification.

## Scope

- Confirm the shared modifier remains installed at all three navigation-stack roots.
- Run the focused interaction tests, complete `MavioTests`, and a simulator build.
- Perform simulator acceptance for mid-gesture tracking, cancel/reverse, committed completion, root behavior, and repeated fast attempts.
- Review the complete diff first for spec compliance, then for code quality, lifecycle safety, and over-engineering.

## Verification

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests

xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO -only-testing:MavioTests

xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO
```

## Acceptance criteria

- Authentication, Home, and Profile satisfy the same leading-edge contract.
- Mid-swipe pages visibly track the finger.
- Short/reversed release stays; committed release returns exactly one level.
- Root, vertical, non-edge, overlapping, and repeated attempts do not corrupt navigation state.
- Spec review and code-quality review have no unresolved blocking findings.
- Unrelated worktree changes remain untouched.
