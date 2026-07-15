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

- [ ] Add a provider whose commit callback performs same-coordinator,
  same-scope force refresh and expose bounded completion without sleeps.
- [ ] Prove current iOS and Android implementations remain pending until the
  probe cancels/releases them; retain this RED evidence without stranding tasks.
- [ ] Define the exact InvalidRequest reason in test expectations before
  production implementation.

### Task 2: Implement iOS live-flight context guard

- [ ] Add a private Sendable current-flight value and `@TaskLocal` holder.
- [ ] Wrap the complete load/commit/discard operation with coordinator identity,
  scope, and flight ID.
- [ ] At `refreshFlight` entry, after cancellation check, compare the task-local
  value with the actor's current flight and throw exact InvalidRequest on match.
- [ ] Test caught and uncaught commit reentry, different scope/coordinator, and
  a stale inherited child that runs after flight completion.

### Task 3: Implement Android live-flight context guard

- [ ] Reuse `CurrentFlightContext`; after `ensureActive`, compare coordinator
  identity and the context flight object with `inFlights[scope]` under mutex.
- [ ] Throw exact `NetworkError.InvalidRequest` on a live same-flight match.
- [ ] Mirror caught/uncaught commit, different scope/coordinator, inherited
  stale-context, and cleanup tests.

### Task 4: Verify, review, and integrate

- [ ] Run focused coordinator tests, full auth/network suites, required gates,
  race/concurrency gates available locally, and release/build checks.
- [ ] Run independent iOS runtime, Android runtime, and cross-platform semantic
  reviews; resolve every confirmed finding.
- [ ] Commit platform package/module changes independently, advance parent
  gitlinks, then close this issue/plan with RED/GREEN and review evidence.
