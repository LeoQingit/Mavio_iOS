# Android App Required Runtime Exact Mirror Plan

**Goal:** Make `AppNetworkingGradleSmokeTest` fail whenever the authoritative
app-networking required-test registry loses, gains, renames, duplicates, or
reclasses an identity.

**Architecture:** Reuse the nested network module's proven source-literal parser
and independent expected class/display-name groups. The Gradle listener remains
responsible for proving every registered identity actually executes and passes.

**Tech Stack:** Kotlin/JVM, Gradle Test task APIs, JUnit, existing smoke tests.

## Constraints

- Keep the mirror independent from the authoritative Gradle map.
- Compare complete class-qualified identities, not substring presence.
- Reject duplicate class blocks and duplicate display names explicitly.
- Do not add production dependencies or public APIs.

### Task 1: Establish RED

- [ ] Add a full expected identity mirror and equality assertion.
- [ ] Prove the old 33-name partial guard omits 38 registered identities.
- [ ] Add mutation probes for missing, extra, renamed, duplicate, and
  class-substituted identities.

### Task 2: Implement exact parsing

- [ ] Parse the single `requiredAppNetworkingTests` literal and its end marker.
- [ ] Fail closed on malformed tokens, duplicate declarations, or unterminated
  maps.
- [ ] Compare actual and expected class-qualified identity sets and exact count.
- [ ] Remove the partial `requiredDisplayNames` containment loop.

### Task 3: Verify and close

- [ ] Run the focused smoke test and mutation self-checks.
- [ ] Run `requiredAppNetworkingTests`, unfiltered module tests, coverage, and
  full module `check` serially.
- [ ] Run independent governance/test-quality review when subagent service is
  available; otherwise record the service limitation and perform local review.
- [ ] Commit app-networking changes, Android parent gitlink, and task docs with
  exact test counts and commit IDs.
