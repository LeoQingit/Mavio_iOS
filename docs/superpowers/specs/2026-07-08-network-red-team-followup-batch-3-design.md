# Network Red-Team Follow-Up Batch 3 Design

## Scope

This batch addresses only the P1/P2 findings from the 2026-07-08 review. It explicitly excludes URL/host/path/baseURL input-defense findings and does not add a hard cap to Gemini memory-backed uploads.

## Design

Runtime fixes use the existing platform semantics rather than new public API. iOS auth failure cleanup must capture the current session generation for every no-gate overlapping failure, so terminal refresh failures cannot leave a newer invalid session in authenticated UI. iOS Gemini file-backed direct upload must match Android: direct `upload, finalize` is not replay-safe and transport retry is disabled.

CI and gate fixes stay conservative. The iOS validator should allow only expected `uses` steps per job, enforce checkout count/path/repository/ref/order, and reject unreviewed actions. CODEOWNERS should make trust-root files visible to review, while branch-protection enforcement remains an external GitHub setting. Required-test hardening should add behavior/source guardrails for the critical tests without pretending to prove arbitrary test body correctness.

Android lifecycle fixes should classify wrapped cancellation consistently in close drain. Upload progress on both platforms should not emit terminal `1.0` after cancellation wins the post-decode window.

## Testing

Each runtime fix gets a focused failing behavior test before implementation. CI validator changes get shell/Ruby fixture tests. Gate truthfulness changes should be tested by existing validator/audit test suites where possible. Final verification runs targeted iOS XCTest/Swift tests and Android Gradle tests for changed modules.
