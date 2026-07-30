Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Verify the integrated Android strict review remediation end to end. Run full Android network test gates, profile-specific checks, stale-symbol audits, whitespace checks, and final code review, then close the local remediation issues with concrete evidence.

## Acceptance criteria

- [x] `:mavio-network:test` passes with JDK 17.
- [x] `:mavio-app-networking:test` passes with JDK 17.
- [x] Debug profile focused verification passes with `-Pmavio.appNetworkProfile=debug`.
- [x] Stale reflection/internal transport audit returns no matches in app glue tests.
- [x] App production OkHttp dependency audit returns no matches.
- [x] Stale production-only environment wording audit returns no matches.
- [x] Git whitespace checks pass for Android root and `mavio-network`.
- [x] Final code review reports no unresolved Critical or Important findings.
- [x] All issues in this remediation batch are marked complete with completion notes.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-redirect-contract-parity.md`
- `docs/superpowers/issues/2026-06-28-android-network-timeout-cancellation-classification.md`
- `docs/superpowers/issues/2026-06-28-android-network-close-lifecycle-remediation.md`
- `docs/superpowers/issues/2026-06-28-android-network-debug-profile-parity.md`
- `docs/superpowers/issues/2026-06-28-android-network-app-boundary-cleanup.md`

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android root final commits: `d0809ba` for app boundary cleanup and `e8045cb` for stale historical debug-gate documentation cleanup.
- Android network submodule final commit: `ef945f3`.
- iOS issue completion commits through `b38a975`.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks`
- Verified debug profile locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' -Pmavio.appNetworkProfile=debug --rerun-tasks`
- Verified stale reflection/internal transport audit:
  `rg -n "Class\\.forName|Proxy\\.newProxyInstance|getConstructor\\(|isAccessible|CollectedHttpResponse|NetworkTransport" /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Verified production OkHttp dependency audit:
  `rg -n 'implementation\("com\.squareup\.okhttp3:okhttp' /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Verified stale production-only/debug wording audit:
  `rg -n "production-only shared environment|runtime debug default gate|shared environment must be declared directly as production|requires production configuration" /Users/leoqin/Developer/Mavio/mavio_android/docs /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main`
- Verified whitespace:
  `git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check`
  `git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check`
- Final code review: PASS. No Critical, Important, or Minor findings.
