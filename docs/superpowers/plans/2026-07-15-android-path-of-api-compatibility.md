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

- [ ] Add a source-contract test that locates all three affected production
  roots and reports every `Path.of` occurrence with a relative path and line.
- [ ] Register the exact test identity in `requiredNetworkTests` and the exact
  smoke mirror, updating the required count once.
- [ ] Run the test before production edits and retain the RED showing all five
  known call sites.

### Task 2: Replace only the unsupported factories

- [ ] Replace generic upload's `Path.of(task.path)` with `Paths.get(task.path)`.
- [ ] Replace replay snapshot root and fingerprint factories with `Paths.get`.
- [ ] Replace Gemini upload and real-backend verification-file factories with
  `Paths.get` and adjust imports only.
- [ ] Rerun the compatibility guard GREEN and verify the production-source grep
  is empty.

### Task 3: Verify, review, and integrate

- [ ] Run focused upload, snapshot, Gemini, and lifecycle tests; nested tests;
  required gates; parent tests; and release assembly with JDK 17.
- [ ] Run `git diff --check` and inspect compiled/release output to confirm no
  production `Path.of` invocation remains.
- [ ] Require independent Android API-compatibility and test-quality reviews to
  report no unresolved finding.
- [ ] Commit nested changes first, then parent module changes plus the resulting
  gitlink, and close the issue/plan with evidence.
