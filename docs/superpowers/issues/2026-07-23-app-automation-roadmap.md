# Land whole-App automation in verified phases

Status: in-progress-p2
Labels: test-automation, ios, roadmap
Priority: P0
Phase: P0-P5
Parent: `docs/app-automation-test-plan.md`
Depends on: None

## Goal

Land the whole-App automation plan as small tickets whose implementation, test evidence,
and independent review can each complete before dependent work starts.

## Phase DAG

1. P0: reconcile inventory, establish the canonical full unit gate, capture coverage,
   integrate CI, then independently review the gate.
2. P1: completed — standardized automation launch behavior in the existing
   `MavioInteractionUITests` target; covered logged-out launch, login/session
   recovery, Home, Profile, logout, and local registration/password reset; added
   the fail-closed Simulator PR gate.
3. P2: split after P1 evidence into media fixtures, import, analysis, Clips, recovery,
   account isolation, and nightly L3 tickets.
4. P3: split after P2 into human-owned device provisioning plus camera, microphone,
   recording quality, interruption, background, storage, and PhotoKit tickets.
5. P4: split after P2/P3 evidence into accessibility, visual matrix, and measured
   performance-baseline tickets.
6. P5: split after earlier gates into real-backend black-box auth, upload/cleanup,
   Simulator-to-device routing, release workflow, and final audit tickets.

P2-P5 tickets are deliberately created only when their dependencies finish so their
scope is based on observed behavior rather than an imagined harness.

## 2026-07-23 scope freeze

Further adversarial P0 evidence-chain expansion is frozen. P0-03g is non-blocking
backlog and P0-04 clean-checkout/remote enforcement is deferred. P1 Simulator UI
automation is complete: two accepted runs each discovered and passed all 11 tests
with no skip/failure/unknown. The fixed verification code `037941` is a
user-authorized public DEBUG-only local fixture used only by registration/reset;
it is not a login password and the P1 smoke does not contact the real backend.
Real credentials and account secrets must never be logged. On 2026-07-24 the three
P1 core journeys passed on Leo's iPhone 15 Pro Max / iOS 26.5.2 with 0 skip/failure;
manual leading-edge navigation also passed. P2 media work and P3 hardware/system
physical-device validation remain pending.

## Working protocol

- One implementation subagent owns one ticket's write scope.
- Every behavior change starts with a failing test at an agreed S1-S6 seam.
- A separate subagent runs the ticket verification and performs spec/test-trust review.
- Review findings return to the implementing subagent; phase-gate reviewers do not
  expand scope while reviewing.
- Each ticket records commands, results, duration, skips, and artifacts before it is
  marked complete.
- Unrelated worktree changes remain untouched.

## Acceptance criteria

- All P0-P5 phase gates from `docs/app-automation-test-plan.md` are represented by
  completed tickets and evidence.
- P0 eight user journeys are automated at the lowest trustworthy layer and at the
  required black-box/device/backend layers.
- No skipped, zero-test, missing-result, device-disconnected, or infrastructure-blocked
  execution can be reported as a successful release gate.
