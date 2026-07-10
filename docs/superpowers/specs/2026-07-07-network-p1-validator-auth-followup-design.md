# Network P1 Validator/Auth Follow-up Design

## Goal

Close the latest P1 review findings without widening public API: harden CI validators against false-green bypasses, align Android auth close commit semantics with iOS, and wire production auth invalidation handlers on both platforms.

## Decisions

- CI validators must fail closed on executable bypasses instead of trying to accept arbitrary shell. The accepted Gradle gate shape is a single direct `./gradlew` invocation with strict dependency verification and required network check tasks.
- iOS critical app coverage matching must be path-boundary aware. `NotMavio/Networking` must not satisfy `Mavio/Networking`.
- iOS dirty-tree validation must include modified tracked files and dirty submodules, not only untracked files.
- Android `AuthSession.commitRefreshedSession` must reject commits after close unless the coroutine carries a matching non-nil refresh commit authorization, matching the existing iOS rule.
- Production shared auth coordinators must call the existing `UserCore.setLoginVC()` invalidation path on terminal shared-session invalidation. The current `setLoginVC()` placeholder remains the app integration seam.

## Out Of Scope

- URL, host, path, and baseURL input-defense changes.
- Android GitHub/remote configuration.
- New public retry/auth APIs.

## Verification

- Add failing probes for every validator bypass class before changing implementations.
- Add Android auth close tests for null-refresh discard and authorized non-null commit-through-close.
- Add source/behavior tests proving production factories pass session invalidation handlers.
- Run focused validators and tests on both projects.
