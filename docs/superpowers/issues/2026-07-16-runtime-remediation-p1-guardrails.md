# Runtime Remediation Phase 2: P1 Guardrails

Status: completed

Severity: P1

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

Several required controls can pass without exercising the behavior they claim
to protect:

- Android required-test tasks can become `NO-SOURCE` and exit successfully.
- Dual-platform transition-first tests can run their negative assertion before
  the worker reaches the contested boundary.
- Android inherited committed-outcome recovery has no direct regression.
- Android sign-out/new-login tests use wall-clock response delays.

## Required Behavior

- Named required-test tasks fail closed when their expected test inventory is
  empty or absent.
- Transition tests use explicit arrival and release handshakes.
- Android directly proves inherited committed success and ordinary failure
  survive retirement during cleanup.
- Sign-out/new-login tests use a deterministic transport barrier.
- GitHub and remote-CI configuration remain out of scope.

## Acceptance

- Each guardrail is first shown to fail against the old test/build behavior.
- No short negative timeout is used as a substitute for arrival proof.
- Exact required identities and mirrors are updated in the same change.
- Local required-test and validator gates pass.

## Resolution

- Required-test tasks fail closed on absent inventory, transition tests use
  explicit handshakes, inherited outcomes have direct controls, and sign-out
  ordering uses deterministic transport barriers.
- The final validator prints `network CI configuration ok`; Android required
  network/app tasks and their inventory verifiers execute successfully.
- GitHub/remote CI remains the approved binding exclusion.
