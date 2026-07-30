# iOS Pair-Local Refresh Scope Terminality Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make raw `TokenRefreshCoordinator.close(scope:)` permanently reject later join, replacement, and new-flight admission for the exact iOS `(coordinator, scope)` pair while preserving commit-admitted work, sibling scopes, and the same scope value on another coordinator.

**Architecture:** Keep `TokenRefreshScope` as immutable UUID identity and add one persistent coordinator-actor-owned `Set<TokenRefreshScope>` for terminal pairs. Admission checks that set before observing or starting a flight and after the existing actor-reentrant pre-reservation hook; `close(scope:)` inserts into the set before it inspects or cancels the current flight. No scope-owned mutable state, new public API, close-completion abstraction, or wrapper change is needed.

**Tech Stack:** Swift 6 actors and task cancellation, SwiftPM, XCTest, the existing nested `Packages/MavioNetwork` repository, and the root shell/Ruby required-test gates.

## Global Constraints

- Approved design: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`.
- Verification evidence: `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/verify-ios-auth-policy.md`, confirmed item `P2-B`.
- Fixed iOS root baseline: `c07695a75db5925a85db5ca12f75bfab4e1c0113`; the current root head inspected for this plan is `c2ee80c12e149decbf1e8b8e2101268498d3a089`, whose committed delta is the approved batch design.
- Fixed and current iOS package baseline: `f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71`.
- The pre-existing modified issue/plan documents and other user-owned untracked planning files are out of scope. Do not revert, reformat, stage, delete, or edit them.
- `TokenRefreshScope` remains immutable identity. Terminal state belongs only to the exact `(coordinator, scope)` pair.
- Close admission before observing/cancelling the current flight. A commit boundary admitted before close may finish; later join, replacement, and fresh-flight admission are forbidden.
- A closed pair rejects with native `CancellationError` and performs no later load, discard, commit, or failure-report callback.
- A sibling scope on the same coordinator and the same scope value on another coordinator remain usable.
- Keep terminal entries persistent for the coordinator lifetime. Defenses for unrealistic client-side request volumes are explicitly excluded.
- Do not add scope-owned reference state, a reset/reopen operation, a public signature, a dependency, a hard deadline, retry-policy changes, or app-wrapper behavior.
- Do not modify app production/tests, Android files, fixtures, `.github/**`, remote CI, branch protection, or any other binding exclusion in the approved design.
- Every production edit follows deterministic RED, GREEN, REFACTOR. Do not use `Task.sleep` or timeout-based absence as concurrency evidence.
- Add required identities only after the `G2-A` exact iOS validator-mirror repair has landed in the execution branch. This plan does not absorb that separate guardrail task.
- This is one reviewable task spanning nested production/tests and the matching
  root registry/gitlink delta. Use nested explicit-path commit -> independent
  package review -> parent explicit registry/gitlink commit -> independent
  parent review; do not split sentinel ownership into a second task.
- Run the cross-platform validator only after all active iOS/Android lanes are
  committed and clean, or against a controller-provisioned pinned clean Android
  checkout.
- Review artifact paths beginning `.superpowers/sdd/reviews/` are rooted at
  `/Users/leoqin/Developer/Mavio/mavio_ios`.

---

## File And Repository Map

### Nested package repository

Root: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`

- Modify `Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift:25-193`: retain actor ownership, add persistent closed-scope state, gate admission, and make close mark terminal before flight cancellation.
- Modify `Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift:519-577`: replace the two existing close tests with terminal variants and add idle, sibling-scope, and cross-coordinator raw-API tests beside them.
- Reuse `CommitTrackingAuthSession`, `BlockingCommitSuccessAuthSession`, `AsyncGate`, `XCTAssertThrowsCancellationErrorAsync`, and `waitUntilDiscardCallCountEquals`; create no new helper type.

### Parent iOS repository

Root: `/Users/leoqin/Developer/Mavio/mavio_ios`

- Modify `Scripts/run-network-unit-tests.sh:334-378`, function `ios_package_required_swift_test_filters`: add the two mandated exact package sentinels.
- Modify `Scripts/validate-network-ci-config.rb:1480-1543`, local `required_filters` in `assert_ios_package_swift_test_guard_behavior`: mirror the same two identities exactly.
- Modify the tracked `Packages/MavioNetwork` gitlink to the package commit created by Task 1.
- Do not modify `Scripts/run-network-coverage.sh`; package required tests are owned by the unit runner and its Ruby mirror.

### Required-registry delta

Add exactly these two identities to both root registries:

```text
TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit
TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator
```

`G2-A` first repairs the baseline from `43/41` to `43/43`. This task then
applies a set delta of `+2` to both live and validator sets, reaching the
controller boundary `45/45`, without overwriting any prior identity. The other
three focused tests remain ordinary neighboring coverage rather than increasing
the per-test required-gate cost.

---

### Task 1: Package Semantics, Required Registries, And Gitlink

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift:519-577`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift:25-193`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh:334-378`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb:1480-1543`
- Advance: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork` gitlink

**Interfaces:**
- Consumes: `TokenRefreshCoordinator.refresh(using:scope:) async throws -> AuthSessionRefreshResult`, `TokenRefreshCoordinator.close(scope:)`, `TokenRefreshScope`, and existing test support in `TokenRefreshCoordinatorTests.swift`.
- Produces: unchanged public/SPI signatures plus private actor-owned `closedScopes: Set<TokenRefreshScope>` and five exact XCTest methods listed below.

- [ ] **Step 0: Verify the `G2-A` prerequisite before any task edit**

Run the exact prerequisite probe shown in the root-registry steps below. It must
exit 0 and the controller ledger must be at package `43/43`. If not, execute the
separate `G2-A` prerequisite; do not repair its omissions here.

- [ ] **Step 1: Add all five raw-scope tests before changing production**

In `TokenRefreshCoordinatorTests`, replace `testClosingCoordinatorBeforeCommitCancelsRefreshFlight` and `testClosingCoordinatorAfterCommitBeginsDoesNotCancelCommitStartedFlight` and add the other three adjacent methods so the complete block is:

```swift
func testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit() async throws {
    let authSession = CommitTrackingAuthSession()
    let coordinator = TokenRefreshCoordinator()
    let scope = TokenRefreshScope()

    await coordinator.close(scope: scope)

    await XCTAssertThrowsCancellationErrorAsync {
        try await coordinator.refresh(using: authSession, scope: scope)
    }

    let state = await authSession.state
    XCTAssertEqual(state.loadCallCount, 0)
    XCTAssertEqual(state.discardCallCount, 0)
    XCTAssertEqual(state.commitCallCount, 0)
    XCTAssertEqual(state.handleRefreshFailureCallCount, 0)
    XCTAssertEqual(state.currentToken, "old-token")
}

func testClosingActivePreCommitScopeRejectsReplacementFlight() async throws {
    let beforeCommitEntered = expectation(description: "before commit entered")
    let beforeCommitGate = AsyncGate()
    let firstAuthSession = CommitTrackingAuthSession()
    let laterAuthSession = CommitTrackingAuthSession()
    let coordinator = TokenRefreshCoordinator(afterPreCommitCancellationCheck: {
        beforeCommitEntered.fulfill()
        await beforeCommitGate.wait()
    })
    let scope = TokenRefreshScope()

    let admittedWaiter = Task {
        try await coordinator.refresh(using: firstAuthSession, scope: scope)
    }
    await fulfillment(of: [beforeCommitEntered], timeout: 1.0)

    await coordinator.close(scope: scope)
    await beforeCommitGate.open()

    await XCTAssertThrowsCancellationErrorAsync {
        try await admittedWaiter.value
    }
    await waitUntilDiscardCallCountEquals(1) {
        let state = await firstAuthSession.state
        return state.discardCallCount
    }

    await XCTAssertThrowsCancellationErrorAsync {
        try await coordinator.refresh(using: laterAuthSession, scope: scope)
    }

    let firstState = await firstAuthSession.state
    let laterState = await laterAuthSession.state
    XCTAssertEqual(firstState.loadCallCount, 1)
    XCTAssertEqual(firstState.discardCallCount, 1)
    XCTAssertEqual(firstState.commitCallCount, 0)
    XCTAssertEqual(firstState.currentToken, "old-token")
    XCTAssertEqual(laterState.loadCallCount, 0)
    XCTAssertEqual(laterState.discardCallCount, 0)
    XCTAssertEqual(laterState.commitCallCount, 0)
}

func testClosingScopeAfterCommitBeginsAllowsAdmittedFlightButRejectsLaterRefresh() async throws {
    let commitStarted = expectation(description: "commit started")
    let commitGate = AsyncGate()
    let admittedAuthSession = BlockingCommitSuccessAuthSession(
        commitStarted: commitStarted,
        commitGate: commitGate
    )
    let laterAuthSession = CommitTrackingAuthSession()
    let coordinator = TokenRefreshCoordinator()
    let scope = TokenRefreshScope()

    let admittedWaiter = Task {
        try await coordinator.refresh(using: admittedAuthSession, scope: scope)
    }
    await fulfillment(of: [commitStarted], timeout: 1.0)

    await coordinator.close(scope: scope)
    await commitGate.open()

    let result = try await admittedWaiter.value
    await XCTAssertThrowsCancellationErrorAsync {
        try await coordinator.refresh(using: laterAuthSession, scope: scope)
    }

    let admittedState = await admittedAuthSession.state
    let laterState = await laterAuthSession.state
    XCTAssertEqual(result.accessToken, "new-token")
    XCTAssertEqual(admittedState.loadCallCount, 1)
    XCTAssertEqual(admittedState.discardCallCount, 0)
    XCTAssertEqual(admittedState.commitCallCount, 1)
    XCTAssertEqual(admittedState.currentToken, "new-token")
    XCTAssertEqual(laterState.loadCallCount, 0)
    XCTAssertEqual(laterState.discardCallCount, 0)
    XCTAssertEqual(laterState.commitCallCount, 0)
}

func testClosingScopeDoesNotCloseSiblingScope() async throws {
    let closedAuthSession = CommitTrackingAuthSession()
    let siblingAuthSession = CommitTrackingAuthSession()
    let coordinator = TokenRefreshCoordinator()
    let closedScope = TokenRefreshScope()
    let siblingScope = TokenRefreshScope()

    await coordinator.close(scope: closedScope)

    await XCTAssertThrowsCancellationErrorAsync {
        try await coordinator.refresh(using: closedAuthSession, scope: closedScope)
    }
    let siblingResult = try await coordinator.refresh(
        using: siblingAuthSession,
        scope: siblingScope
    )

    let closedState = await closedAuthSession.state
    let siblingState = await siblingAuthSession.state
    XCTAssertEqual(closedState.loadCallCount, 0)
    XCTAssertEqual(closedState.commitCallCount, 0)
    XCTAssertEqual(siblingResult.accessToken, "new-token")
    XCTAssertEqual(siblingState.loadCallCount, 1)
    XCTAssertEqual(siblingState.discardCallCount, 0)
    XCTAssertEqual(siblingState.commitCallCount, 1)
}

func testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator() async throws {
    let closedAuthSession = CommitTrackingAuthSession()
    let openAuthSession = CommitTrackingAuthSession()
    let closedCoordinator = TokenRefreshCoordinator()
    let openCoordinator = TokenRefreshCoordinator()
    let sharedScope = TokenRefreshScope()

    await closedCoordinator.close(scope: sharedScope)

    await XCTAssertThrowsCancellationErrorAsync {
        try await closedCoordinator.refresh(using: closedAuthSession, scope: sharedScope)
    }
    let openResult = try await openCoordinator.refresh(
        using: openAuthSession,
        scope: sharedScope
    )

    let closedState = await closedAuthSession.state
    let openState = await openAuthSession.state
    XCTAssertEqual(closedState.loadCallCount, 0)
    XCTAssertEqual(closedState.commitCallCount, 0)
    XCTAssertEqual(openResult.accessToken, "new-token")
    XCTAssertEqual(openState.loadCallCount, 1)
    XCTAssertEqual(openState.discardCallCount, 0)
    XCTAssertEqual(openState.commitCallCount, 1)
}
```

These tests use only positive expectations/gates already present in the file. The one-second XCTest waits are deadlock guards for positive arrival, not negative timing assertions.

- [ ] **Step 2: Run the five tests and record deterministic RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.TokenRefreshCoordinatorTests/(testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit|testClosingActivePreCommitScopeRejectsReplacementFlight|testClosingScopeAfterCommitBeginsAllowsAdmittedFlightButRejectsLaterRefresh|testClosingScopeDoesNotCloseSiblingScope|testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator)$'
```

Expected RED against package `f792c972...`:

- `testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit` fails because the post-close refresh loads and commits.
- `testClosingActivePreCommitScopeRejectsReplacementFlight` fails because a replacement flight loads after the first cancelled flight drains.
- `testClosingScopeAfterCommitBeginsAllowsAdmittedFlightButRejectsLaterRefresh` fails only at the later-refresh rejection; the admitted commit succeeds.
- The sibling-scope and cross-coordinator controls pass on the baseline. Their passing RED-phase result is intentional: they protect pair-locality from an over-broad fix.
- The command exits non-zero because the three missing terminality behaviors fail. A compile error, timeout, or failure before the named assertions is not an acceptable RED; fix the test and rerun until the failure is behavioral.

- [ ] **Step 3: Add the minimal coordinator-local terminal state**

In `TokenRefreshCoordinator.swift`, add the set beside `inFlights`:

```swift
private var inFlights: [TokenRefreshScope: TokenRefreshFlight] = [:]
private var closedScopes: Set<TokenRefreshScope> = []
private var nextFlightID: UInt64 = 0
```

At the top of every `refreshFlight` loop, preserve caller-cancellation precedence and then reject the terminal pair before reading a flight:

```swift
while true {
    try Task.checkCancellation()
    try ensureScopeIsOpen(scope)
    let currentFlight = activeFlight(for: scope)
```

After the actor-reentrant `beforeReservingActiveFlight` hook returns, recheck before the reservation can join the captured flight:

```swift
await beforeReservingActiveFlight?()
try ensureScopeIsOpen(scope)
let waiterID: UInt64
switch reservation.reserve(on: flight) {
```

Immediately before creating a fresh flight, keep the existing cancellation check and add the pair check:

```swift
try Task.checkCancellation()
try ensureScopeIsOpen(scope)
let flight = startFlight(using: authSession, scope: scope)
inFlights[scope] = flight
```

Replace `close(scope:)` and add the private helper directly after it:

```swift
@_spi(AuthSessionRefreshLoading)
public func close(scope: TokenRefreshScope) {
    closedScopes.insert(scope)

    guard let flight = inFlights[scope] else {
        return
    }

    if flight.cancelAll() {
        inFlights[scope] = nil
    }
}

private func ensureScopeIsOpen(_ scope: TokenRefreshScope) throws {
    guard !closedScopes.contains(scope) else {
        throw CancellationError()
    }
}
```

Do not remove a scope from `closedScopes` in completion cleanup. Do not move the state to `TokenRefreshScope`, because that would make one coordinator poison another. Do not cancel a flight whose `beginCommitIfObserved()` boundary has already made `cancelAll()` return `false`; the existing flight owns completion for its admitted waiter.

- [ ] **Step 4: Run focused GREEN and neighboring close/reentry coverage**

First rerun the exact five-test command from Step 2.

Expected GREEN: five tests execute and pass; idle/active/after-commit later sessions observe zero loads and commits; the admitted commit observes one load and one commit; sibling and other-coordinator sessions each observe one load and one commit.

Then run the whole coordinator suite:

```bash
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.TokenRefreshCoordinatorTests/'
```

Expected: all `TokenRefreshCoordinatorTests` pass, including cancellation precedence, same-flight sharing, callback reentry, commit failure, discard, and stale-context controls. In particular, unrelated completed scopes still start later flights unless that exact pair was explicitly closed.

- [ ] **Step 5: Run strict-concurrency package verification**

```bash
swift test --package-path Packages/MavioNetwork \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warn-concurrency
```

Expected: the full package suite passes with no new strict-concurrency diagnostic from `closedScopes`, test task captures, or actor isolation.

- [ ] **Step 6: Record the REFACTOR decision and rerun behavior evidence**

Refactor only if a private actor helper removes duplication without changing
admission order or persistent terminal state. Otherwise record
`no refactor needed`. Rerun the exact five-test command, whole coordinator suite,
and strict-concurrency package command.

- [ ] **Step 7: Commit and independently review package-owned files**

```bash
git -C Packages/MavioNetwork diff --check
git -C Packages/MavioNetwork diff -- \
  Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift \
  Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift
git -C Packages/MavioNetwork status --short
git -C Packages/MavioNetwork add \
  Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift \
  Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift
git -C Packages/MavioNetwork commit -m "fix: make refresh scope close terminal"
```

Expected: `diff --check` is silent; only the two listed package files are staged; the package commit succeeds; `git -C Packages/MavioNetwork status --short` is clean afterward.

Dispatch an independent package reviewer against the package SHA and this full
Task 1. Require `CLEAN` in
`.superpowers/sdd/reviews/ios-refresh-scope-task-1-package.md` before touching
the parent gitlink or registry files.

#### Root Registry And Gitlink Steps In The Same Task

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh:334-378`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb:1480-1543`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork` gitlink

These steps consume the independently reviewed package SHA and produce identical
shell/Ruby required sets at `45/45` plus a parent gitlink resolving to that SHA.

- [ ] **Step 8: Reverify the `G2-A` registry prerequisite before parent editing**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
ruby -e '
body = File.read("Scripts/validate-network-ci-config.rb")
required = %w[
  NetworkRequestEpochLeaseTests/testRefreshSuccessCommittedBeforeFinishTimeRetirementIsDelivered
  NetworkRequestEpochLeaseTests/testEscapedChildBorrowKeepsLeaseFencedUntilChildFinishes
]
missing = required.reject { |identity| body.include?(identity) }
abort("G2-A prerequisite missing: #{missing.join(", ")}") unless missing.empty?
'
```

Expected: exit 0 and no output. If it fails, leave the package commit intact and execute the separate `G2-A` guardrail task first; do not repair the stale mirror opportunistically in this P2-B slice.

- [ ] **Step 9: Add the same two exact filters to the shell authority and Ruby mirror**

In `ios_package_required_swift_test_filters`, place these lines beside the existing `TokenRefreshCoordinatorTests` entries:

```text
	TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit
	TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator
```

In `assert_ios_package_swift_test_guard_behavior`'s `required_filters`, add the exact mirror entries:

```ruby
"TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit",
"TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator",
```

Do not add aliases, substrings, renamed old tests, or the other three focused controls. Preserve all identities introduced by `G2-A` and by any earlier runtime batch task.

- [ ] **Step 10: Verify syntax and exact registry multiplicity before committing**

```bash
bash -n Scripts/run-network-unit-tests.sh
ruby -c Scripts/validate-network-ci-config.rb
ruby -e '
files = %w[Scripts/run-network-unit-tests.sh Scripts/validate-network-ci-config.rb]
required = %w[
  TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit
  TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator
]
files.each do |path|
  body = File.read(path)
  required.each do |identity|
    count = body.scan(identity).length
    abort("#{path}: expected #{identity} once, found #{count}") unless count == 1
  end
end
'
```

Expected: shell syntax exits 0; Ruby prints `Syntax OK`; the multiplicity probe exits 0 with no output.

- [ ] **Step 11: Commit the root registry and gitlink delta without staging user files**

```bash
git status --short
git add \
  Packages/MavioNetwork \
  Scripts/run-network-unit-tests.sh \
  Scripts/validate-network-ci-config.rb
git diff --cached --check
git diff --cached --name-only
git commit -m "test: require terminal refresh scope coverage"
```

Expected staged names are exactly:

```text
Packages/MavioNetwork
Scripts/run-network-unit-tests.sh
Scripts/validate-network-ci-config.rb
```

The commit must not include any `docs/superpowers/issues/**`, `docs/superpowers/plans/**`, `.superpowers/sdd/**`, or other user-owned file.

Dispatch a different independent reviewer against the parent SHA. Require
`CLEAN` in `.superpowers/sdd/reviews/ios-refresh-scope-task-1-parent.md`; the
review must prove the parent gitlink equals the reviewed package SHA, the two
registry deltas are exact, and no other parent path changed.

- [ ] **Step 12: Run the serialized root exact-validator and package required-test phase**

Run from a clean committed network-file state after `G2-A`, with the Android sibling path fixed explicitly:

```bash
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  ruby Scripts/validate-network-ci-config.rb

MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  ./Scripts/run-network-unit-tests.sh __run_phase phase_ios_package_tests
```

Expected:

- The Ruby validator exits 0 and its mutation probes continue rejecting a missing required package identity and a zero-test filtered run.
- The iOS package phase first passes the full package suite, then `swift test list` finds each required identity exactly, and each anchored filter executes exactly one passing test.
- Both new terminality identities are independently executed by the required gate.
- If the validator reports dirty Android network paths owned by another in-progress batch task, run it against the designated clean Android baseline checkout or report that environmental conflict. Do not weaken or skip the validator and do not represent the blocked run as passing.

- [ ] **Step 13: Run final repository and baseline checks**

```bash
git -C Packages/MavioNetwork rev-parse HEAD
git ls-files --stage Packages/MavioNetwork
git -C Packages/MavioNetwork status --short
git status --short
```

Expected: the package head equals the parent gitlink object ID; the package worktree is clean; the root shows no task-owned source, test, script, or gitlink changes. Pre-existing user-owned documentation and `.superpowers/sdd` files may remain and must be left untouched.

---

## Acceptance Matrix

| Requirement | Deterministic evidence |
| --- | --- |
| Idle raw close is terminal | `testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit` observes native cancellation and zero callbacks. |
| Active pre-commit close drains/cancels and forbids replacement | `testClosingActivePreCommitScopeRejectsReplacementFlight` gates before commit, closes, observes discard once, then observes zero later callbacks. |
| Commit-admitted flight may finish; later join/replacement is forbidden | `testClosingScopeAfterCommitBeginsAllowsAdmittedFlightButRejectsLaterRefresh` gates inside commit, closes, completes exactly one commit, then rejects a later session before load. |
| Sibling scope remains valid | `testClosingScopeDoesNotCloseSiblingScope` rejects the closed scope and commits once on a different scope in the same coordinator. |
| Same scope value remains valid on another coordinator | `testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator` rejects only the first coordinator and commits once on the second. |
| Close wins admission before flight observation | `closedScopes.insert(scope)` is the first statement in `close(scope:)`; `ensureScopeIsOpen` precedes `activeFlight(for:)`. |
| No join after actor reentrancy | The active-flight path calls `ensureScopeIsOpen` immediately after `beforeReservingActiveFlight` returns and before `reserve(on:)`. |
| Terminality persists after cleanup | `clearInFlightIfNeeded` changes only `inFlights`; no code removes entries from `closedScopes`. |
| Public/SPI surface unchanged | Existing `TokenRefreshScope`, `refresh`, `refreshFlight`, and `close(scope:)` signatures are unchanged; new state/helper are private. |
| Root required governance is synchronized | The two mandated identities occur exactly once in both `ios_package_required_swift_test_filters` and Ruby `required_filters`, then run through anchored one-test filters. |

## Self-Review

- **Spec coverage:** One task maps idle terminality, active pre-commit cancellation, commit-admitted durability, later-join/replacement rejection, sibling validity, cross-coordinator validity, persistent pair-local state, native cancellation, required registries, and independent package/root verification.
- **Scope control:** No app, Android, workflow, dependency, public API, retry, deadline, wrapper, or unrelated guardrail change is included. `G2-A` remains an explicit sequencing prerequisite rather than hidden scope growth.
- **Type consistency:** `closedScopes` is `Set<TokenRefreshScope>`; `TokenRefreshScope` already conforms to `Hashable`; `ensureScopeIsOpen(_:) throws` is actor-isolated and every call site already executes in `refreshFlight` actor isolation.
- **Ordering consistency:** caller cancellation -> closed-pair admission -> current-flight lookup/reentry -> post-suspension closed-pair admission -> waiter reservation; fresh-flight creation receives a final closed-pair check; close records terminality before flight lookup/cancellation.
- **RED/GREEN integrity:** Three terminality tests fail behaviorally on the fixed package baseline, two pair-local controls pass, and production is edited only after that result is observed. Focused, neighboring, strict-concurrency, registry, and full package gates follow GREEN.
- **Placeholder scan:** Complete. Every edit has exact files, names, code, commands, and expected outcomes; no implementation placeholder remains.
