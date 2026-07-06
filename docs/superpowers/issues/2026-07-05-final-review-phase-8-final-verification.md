# Final Review Phase 8: Final Cross-Repo Verification

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Refresh final cross-repo pins after code/doc commits and run the end-to-end verification plus multi-agent review.

## Acceptance criteria

- [x] iOS `.github/network-ci/android-ref.txt` matches the final Android behavior/docs commit that iOS CI should validate.
- [x] Android `.github/network-ci/ios-ref.txt` matches the final iOS behavior/docs commit that Android CI should validate.
- [x] iOS validators and network package tests pass or any environment-only blocker is documented with evidence.
- [x] Android validators and network/app-networking checks pass.
- [x] Multi-agent review request was attempted; no callable subagent tool was exposed in this session, so no fabricated review result is recorded.
- [x] Worktrees are clean except for intentional unpushed branch state.

## Completion notes

- Historical phase-8 iOS -> Android pin was Android `6edf2012c2e4fe2398e26c37feb9541ffa1168c4`; `.github/network-ci/android-ref.txt` is the current source of truth.
- Historical phase-8 Android -> iOS pin was iOS `4d8218326b05e00e6b2e7809f419950fbab55931`; the Android `.github/network-ci/ios-ref.txt` file is the current source of truth.
- Earlier final-review pins `adb910d7f9d65deb3e8f26eadb654e94d30eccc0`, `7abc9db102372dbab1087a50f1ace4fbc0b7fd2a`, `251e08e04bfd933cb732f89d2d2143eeb4d7ab46`, `7c7750350c2d72a09894b4ba03daaa3623bb925f`, `3d739670e70b7e622392561380db0cdd81a0c7a1`, and `8b429015041795141ba074151cb8f89827c25b5f` are historical phase-8 values, not the current cross-repo pins after the July 5 rereview cleanup.
- Cross-repo pins intentionally target the latest substantive counterpart commit, not the final pin-only commit. Two repositories cannot both pin the other's final pin-only commit without creating an endless hash chase.
- Verified iOS with `ruby Scripts/validate-network-ci-config.rb` and `swift test --package-path Packages/MavioNetwork`.
- Verified Android with `bash Scripts/validate-network-ci-config.sh`, `bash Scripts/validate-gradle-dependency-verification.sh`, `bash Scripts/validate-gradle-dependency-verification-tests.sh`, and `./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check`.

## Human-Owned Release Gate Blockers

- Configure `MAVIO_ANDROID_REPO_TOKEN` if the Android repository is private.
- Configure real-backend verification secrets/variables before relying on manual real-backend release validation.
- Add the network unit jobs to protected branch or release ruleset required checks after the workflows have run at least once.
- Production certificate/SPKI pinning remains a separate HITL security/API decision in `docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md`.

## Blocked by

No code-level blocker for this verification record. The human-owned release gates above remain open before claiming GitHub-enforced release protection.
