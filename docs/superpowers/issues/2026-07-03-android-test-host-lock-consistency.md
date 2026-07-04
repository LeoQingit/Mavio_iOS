Status: complete

## What to build

Refresh Android test-host dependency locks after adding the app-facing instrumentation dependency, using Gradle lock generation rather than manual dependency edits.

## Acceptance criteria

- [x] `debugAndroidTestCompileClasspath` resolves Kotlin stdlib to a single locked version.
- [x] `debugAndroidTestRuntimeClasspath` resolves Kotlin stdlib to a single locked version.
- [x] `:mavio-android-test-host:compileDebugAndroidTestKotlin` passes.
- [x] No unrelated dependency upgrade is introduced outside the lock state required by the new instrumentation dependency.

## Blocked by

Complete.

## Completion notes

- Lockfiles were refreshed with Gradle `--write-locks` for the affected Android test-host compile and runtime classpaths.
- Android test-host instrumentation compile passed after lock refresh.
