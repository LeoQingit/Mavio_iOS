# Refresh Callback Same-Scope Reentry Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`.

**Goal:** Replace the dual-platform same-flight callback self-deadlock with a
prompt, existing InvalidRequest error while preserving all legal concurrency.

**Architecture:** iOS adds a private `@TaskLocal` value containing coordinator
identity, scope, and flight ID around the whole flight operation. Android reuses
its existing `CurrentFlightContext` and checks object identity against the
scope's current `inFlights` entry. Both entry guards first honor caller
cancellation, then reject only a live same-flight match with the exact shared
reason. Active-flight validation prevents stale inherited context from blocking
later work.

**Tech Stack:** Swift Concurrency/XCTest; Kotlin coroutines/JUnit; existing
single-flight coordinators and platform error models.

## Global constraints

- iOS and Android may be implemented concurrently with disjoint write sets.
- Use existing InvalidRequest errors and one exact shared reason string.
- Context covers load, commit, and discard callbacks; commit is the required
  public regression scenario.
- Match coordinator + scope + live flight identity. Scope-only or context-only
  rejection is forbidden because it creates false positives.
- Preserve cancellation precedence and all accepted auth/session semantics.

### Task 1: Establish dual-platform deadlock REDs

- [x] Add a provider whose commit callback performs same-coordinator,
  same-scope force refresh and expose bounded completion without sleeps.
- [x] Prove current iOS and Android implementations remain pending until the
  probe cancels/releases them; retain this RED evidence without stranding tasks.
- [x] Define the exact InvalidRequest reason in test expectations before
  production implementation.

### Task 2: Implement iOS live-flight context guard

- [x] Add a private Sendable current-flight value and `@TaskLocal` holder.
- [x] Wrap the complete load/commit/discard operation with coordinator identity,
  scope, and flight ID.
- [x] At `refreshFlight` entry, after cancellation check, compare the task-local
  value with the actor's current flight and throw exact InvalidRequest on match.
- [x] Test caught and uncaught commit reentry, different scope/coordinator, and
  a stale inherited child that runs after flight completion.

### Task 3: Implement Android live-flight context guard

- [x] Reuse `CurrentFlightContext`; after `ensureActive`, compare coordinator
  identity and the context flight object with `inFlights[scope]` under mutex.
- [x] Throw exact `NetworkError.InvalidRequest` on a live same-flight match.
- [x] Mirror caught/uncaught commit, different scope/coordinator, inherited
  stale-context, and cleanup tests.

### Task 4: Verify, review, and integrate

- [x] Run focused coordinator tests, full auth/network suites, required gates,
  race/concurrency gates available locally, and release/build checks.
- [x] Run independent iOS runtime, Android runtime, and cross-platform semantic
  reviews; resolve every confirmed finding.
- [x] Commit platform package/module changes independently, advance parent
  gitlinks, then close this issue/plan with RED/GREEN and review evidence.

## Completion evidence

- RED: both commit callbacks remained pending until their bounded probes opened
  an explicit escape path; Android also reproduced the completed-but-mapped
  stale-context false positive before the atomic flight-mutex correction.
- GREEN: iOS coordinator and TSan 42/42; iOS package required runner GREEN;
  Android coordinator 92/92; Android required runtime gate 77/77.
- Direct load/commit/discard, different scope/coordinator, stale inherited
  context against both no flight and a newer active flight, uncaught cleanup,
  and cancellation precedence are covered on both platforms.
- Final reviews: iOS, Android, and cross-platform parity all `0 findings` after
  correcting the Android RED cleanup and detached-test Job drainage.
- Commits: iOS package `2652466`; Android module `ef5186c`; Android parent
  `98adb38`; iOS parent/gates `c87b643`.
