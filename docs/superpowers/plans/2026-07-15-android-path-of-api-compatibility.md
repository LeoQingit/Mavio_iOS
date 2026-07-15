# Android Path.of API Compatibility Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`.

**Goal:** Eliminate Android API 34-only `Path.of` bytecode from every production
path while preserving current path and upload semantics on minSdk 26.

**Architecture:** Use the platform's existing `Paths.get` factory directly.
One source-contract test discovers the parent checkout and scans only affected
`src/main` roots. Register that exact guard in the nested required-test map and
its smoke mirror; behavior tests continue to cover each caller.

**Tech Stack:** Kotlin/JVM, Java NIO, Android minSdk 26, Gradle, JUnit, JDK 17.

## Global constraints

- Production edits are limited to the five confirmed call sites in
  `mavio-network`, `mavio-app-networking`, and
  `mavio-real-backend-test-support`.
- Do not alter exception mapping, path normalization, file-size checks,
  snapshot ownership, or upload semantics.
- The source guard scans `src/main` only; host-only tests are out of runtime
  scope.
- No desugaring/plugin/dependency/public API changes.

### Task 1: Establish a discriminating compatibility RED

- [x] Add a source-contract test that locates all three affected production
  roots and reports every `Path.of` occurrence with a relative path and line.
- [x] Register the exact test identity in `requiredNetworkTests` and the exact
  smoke mirror, updating the required count once.
- [x] Run the test before production edits and retain the RED showing all five
  known call sites.

### Task 2: Replace only the unsupported factories

- [x] Replace generic upload's `Path.of(task.path)` with `Paths.get(task.path)`.
- [x] Replace replay snapshot root and fingerprint factories with `Paths.get`.
- [x] Replace Gemini upload and real-backend verification-file factories with
  `Paths.get` and adjust imports only.
- [x] Rerun the compatibility guard GREEN and verify the production-source grep
  is empty.

### Task 3: Verify, review, and integrate

- [x] Run focused upload, snapshot, Gemini, and lifecycle tests; nested tests;
  required gates; parent tests; and release assembly with JDK 17.
- [x] Run `git diff --check` and inspect compiled/release output to confirm no
  production `Path.of` invocation remains.
- [x] Require independent Android API-compatibility and test-quality reviews to
  report no unresolved finding.
- [x] Commit nested changes first, then parent module changes plus the resulting
  gitlink, and close the issue/plan with evidence.

## Completion evidence

- RED named all five API 34 call sites before production edits.
- SDK metadata independently establishes `Path.of` API 34 versus `Paths.get`
  API 26.
- Matcher-review RED proved the initial literal scanner missed valid equivalent
  spellings; the final token-tolerant matcher and synthetic test are GREEN.
- Final verification: required 75/75, nested `check`, parent module tests, jar
  scan, source scan, and 45-task release assembly GREEN.
- Reviews after correction: runtime/API `0/0/0`; test/gate `0/0/0`.
- Commits: nested `2b970bf`; Android parent `3892acc`.
