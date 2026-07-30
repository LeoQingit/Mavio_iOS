# Deliver Android refresh fatal outcomes once

Status: completed
Type: AFK
Priority: P2

## Parent

- Design: `docs/superpowers/specs/2026-07-17-android-observed-fatal-single-delivery-design.md`
- Plan: `docs/superpowers/plans/2026-07-17-android-observed-fatal-single-delivery.md`
- Diagnosis: `.superpowers/sdd/diagnose-android-fatal-refresh-static.md`
- Stress evidence: `.superpowers/sdd/diagnose-android-fatal-refresh-stress.md`

## Problem

An Android refresh waiter can consume a fatal flight result before asynchronous
lifecycle cleanup removes the completed flight. A concurrent later
`closeAndDrain()` can still snapshot that flight and replay its `taskFailure`,
delivering the same fatal twice. Isolated full-module tests reproduced the race.

## Decision

Explicit cleanup `drainFailure` remains drain-owned and is always visible to a
drain. A flight's primary `taskFailure` or result failure is visible to a later
drain only when no waiter has observed the result. Lifecycle membership decides
what close must await; it does not restore ownership of an already delivered
outcome.

## Acceptance criteria

- [x] After a waiter consumes a fatal refresh result, a later drain that
  snapshots the still-registered flight completes without rethrowing it.
- [x] The same rule covers a wrapped fatal raised during pre-commit discard.
- [x] An unobserved fatal result remains deliverable by a later drain.
- [x] Explicit `drainFailure` remains drain-visible regardless of result
  observation.
- [x] Tests use lifecycle barriers, not timing or stress probability.
- [x] No public API or new auth state-machine state is added.
- [x] Focused, required, full-module, and isolated regression gates pass.

## Resolution

- Nested commit: `5e18e8533f4e0f147a9a6f5ce05033c0e3954951`.
- Parent integration: `2d9ff4c6531c9c15ced8a01a56685ec386ae9aeb`.
- Old behavior failed both deterministic barrier tests; final coordinator class
  passed 110/110.
- Required network, 735-test full module, ten isolated stress runs, and two
  strict isolated dual-module coordinator gates passed.
- Two nested reviewers and one parent reviewer returned CLEAN.
- Upload Task 5 is PASS with API-26 runtime explicitly unavailable.

## Exclusions

- Do not change reentrant close's separately documented dual-observer contract.
- Do not change refresh retry policy, fatal classification, or scope ownership.
- Do not change iOS behavior; this is an Android duplicate-delivery defect.
- No GitHub or remote-CI changes.
