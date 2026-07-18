# iOS Canonical Fixture Evidence

Status: completed

Severity: P2

Spec: `docs/superpowers/specs/2026-07-18-project-audit-p2-remediation-design.md`

Plan: `docs/superpowers/plans/2026-07-18-project-audit-p2-remediation.md`

## Problem

Local iOS SwiftPM unit and coverage phases inherit an ambient contract-fixture
override. Their required checksum can therefore authenticate a non-canonical
fixture tree and its adjacent regenerated manifest.

## Required Outcome

- Package test and coverage phases locally export the repository canonical
  fixture path.
- The binding covers primary, list, exact-filter, coverage, and codecov-path
  SwiftPM invocations.
- The caller environment is not mutated after a phase returns.
- The validator runs both phases under a spoofed ambient value and proves each
  SwiftPM subprocess sees the canonical path.
- Direct fixture-loader override support remains available outside the gates.

## Resolution

Implemented by iOS root commits
`50145e8adc3983b385b3d4f624c00a7425453470`,
`dfcdb7051419b1def8add2efc45329d45aa0b6d5`, and
`787890000a6de05d5fcf306c9c875b9548875fa7`.

Unit and coverage/codecov spoof mutations produced discriminating RED
failures. Same-shell probes prove the local binding does not leak, and every
fake SwiftPM invocation observes the canonical fixture root. Shell and Ruby
syntax checks passed; a clean isolated layout using the existing pinned
Android commit completed the full validator with
`network CI configuration ok`. The real workspace continues to reject the
deliberately unmodified Android GitHub pin mismatch. Independent re-review
reported no remaining findings.
