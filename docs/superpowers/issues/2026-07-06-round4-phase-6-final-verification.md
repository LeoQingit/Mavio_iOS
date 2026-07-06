## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: complete
Label: complete

Run final verification, refresh cross-repo pins once after substantive commits, and dispatch read-only multi-agent review for the implemented scope.

## Acceptance criteria

- [x] iOS `Packages/MavioNetwork` tests pass.
- [x] iOS backend smoke tests pass.
- [x] iOS network CI validator passes.
- [x] Android network/app tests pass.
- [x] Android network CI validator passes.
- [x] Standalone `mavio-network` strict-mode gate probe passes.
- [x] Read-only multi-agent review reports no unresolved P0/P1/P2 in implemented scope.
- [x] Cross-repo pins are refreshed once according to the documented non-recursive policy.

## Verification notes

- iOS `swift test --package-path Packages/MavioNetwork`: 459 tests, 0 failures.
- iOS `swift test --package-path Tools/MavioBackendSmoke`: 24 tests, 0 failures.
- iOS `ruby Scripts/validate-network-ci-config.rb`: `network CI configuration ok`.
- Android `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks`: `BUILD SUCCESSFUL`.
- Android `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh`: exit 0.
- Final review found the iOS app-hosted XCTest real-backend release gate still accepted the local default verification-code fallback. Fixed by iOS commit `9f58895ce1e9bfb8471633b8e08927ba10f8b642`.
- Android commit `c54a11d4aef1a6cca4556ca47dadaa49b21d5f2d` closes the final Android instrumentation release-gate fallback parity issue.
- Previous Android pin-only refresh commit `5aeff2905401b7c11ab81bba5ea5443408d5d141` updated `.github/network-ci/ios-ref.txt` to the fixed iOS commit.
- Final read-only runtime/parity, CI/pin, and docs/governance reviews reported no remaining P0/P1/P2 after the follow-up fixes.

## Prerequisites

- `2026-07-06-round4-phase-5-docs-issue-metadata-cleanup.md` is complete.
