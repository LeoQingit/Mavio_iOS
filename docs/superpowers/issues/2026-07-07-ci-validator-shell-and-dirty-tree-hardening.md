Status: complete

# CI Validator Shell And Dirty Tree Hardening

## What to build

Harden the iOS and Android CI validator scripts so false-green workflows and dirty tree states cannot bypass the network quality gates.

## Acceptance criteria

- [x] Android Gradle dependency verification validator rejects conditional jobs/steps, custom shell/env bypasses, shell functions, traps, background execution, and extra executable shell around the Gradle gate.
- [x] iOS coverage validator matches critical paths by directory boundary, so spoof paths like `NotMavio/Networking` do not count.
- [x] iOS Gradle hardening rejects multiple Gradle command segments and shell separators that can hide a non-strict invocation.
- [x] iOS dirty-tree validation fails for modified tracked files and dirty submodules, not only untracked files.
- [x] Focused validator test suites pass.

## Blocked by

None - can start immediately.
