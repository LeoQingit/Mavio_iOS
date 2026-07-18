# iOS Canonical Fixture Evidence

Status: ready-for-agent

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

