Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Keep OkHttp behind the core `mavio-network` transport boundary and make app glue tests exercise public behavior instead of reflection into internal core types. The app module should not have a production OkHttp dependency, and tests should use public `NetworkClient` paths plus MockWebServer.

## Acceptance criteria

- [x] `mavio-app-networking` no longer declares production `implementation("com.squareup.okhttp3:okhttp:...")`.
- [x] MockWebServer remains available for tests.
- [x] A source audit test fails if app main sources import `okhttp3`.
- [x] `MavioAPIClientTest` no longer uses reflection to instantiate `NetworkTransport`, `CollectedHttpResponse`, or internal `NetworkClient` constructors.
- [x] App glue behavior tests pass through public APIs and MockWebServer.
- [x] Full `:mavio-app-networking:test` passes.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-debug-profile-parity.md`

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android root commit: `d0809ba`.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppNetworkingSourceAuditTest --rerun-tasks`
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --rerun-tasks`
- Verified stale reflection/internal transport audit:
  `rg -n "Class\\.forName|Proxy\\.newProxyInstance|getConstructor\\(|isAccessible|NetworkTransport|CollectedHttpResponse" /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Verified production OkHttp dependency audit:
  `rg -n 'implementation\("com\.squareup\.okhttp3:okhttp' /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Spec review: PASS.
- Code quality review: PASS after re-review; no remaining Critical, Important, or Minor findings.
