# Auth Invalidation State-Only Contract

Status: complete
Priority: P2
Type: AFK

## What to build

Remove the dual-platform `sessionInvalidationHandler` side-effect API and make generation-checked login-required state the sole terminal auth invalidation contract.

## Acceptance criteria

- [x] iOS terminal auth cleanup publishes login-required state without invoking an external invalidation callback.
- [x] Android terminal auth cleanup publishes `MavioAPIClient.loginRequiredState` without invoking an external invalidation callback.
- [x] Successful replacement login publishes login-required `false` and cannot be overwritten by stale detached invalidation work.
- [x] Callback fields, constructor/factory parameters, public overloads, callback-only hooks, and callback-only tests are removed on both platforms.
- [x] Android retains the Java-callable `configureShared(DeviceInfoProvider)` entry point.
- [x] Existing cancellation, close, refresh cleanup, and session-generation policies remain unchanged.
- [x] Focused and full dual-platform tests plus fresh specification/concurrency reviews pass.

## Blocked by

None - owner selected the state-only contract.

## Design

See `docs/superpowers/specs/2026-07-11-auth-invalidation-state-only-design.md`.

## Completion evidence

- Decision and plan commit: `ffdf767`.
- iOS runtime/tests commit: `1a1967d`; required unit/coverage gate mapping commit: `e69be6b`.
- Android runtime, API, tests, required registry, and smoke gate commit: `217130a`.
- RED: source/API-shape tests failed while callback fields, methods, hooks, and facade overloads remained. Local required gates also failed on retired callback-semantic test names.
- GREEN: iOS production has no callback/authorization path; Android production has no callback parameter, overload, storage, or invocation. State-only source guards pass.
- iOS verification: package tests, backend smoke tests, 167 `NetworkWiringTests`, 18 backend configuration tests, and full app scheme passed. Unit result-name assertions passed.
- Android verification: 199 app-networking tests passed; coordinator 98/98 and API client 72/72 passed; JaCoCo, critical coverage, strict core/app checks, and all 33 required checks passed.
- Review fixes restored ordinary/cancellation/fatal missing-token error precedence, the three-participant pending-clear sealing race, and truthful required-test registries.
- Three fresh final reviews passed with no P1/P2 findings across parity/specification, auth concurrency/API, and test-gate truthfulness.
- The aggregate iOS coverage gate still fails closed on the pre-existing `AppNetworkEnvironmentProvider.swift` critical-file threshold (76% versus 80%). That file is in the explicitly excluded baseURL defense scope; this batch neither lowered the threshold nor changed the file.
- One isolated strict Android invocation timed out downloading Gradle into a fresh private home, and one combined check encountered fixed-port 9000 contention. Cached strict checks and the standalone required task passed after the environmental blockers were absent.
