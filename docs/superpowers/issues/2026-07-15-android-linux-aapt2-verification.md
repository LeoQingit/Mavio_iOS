# Verify Android release AAPT2 on macOS and Linux

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 4
- Review evidence: `mavio_android/.superpowers/sdd/final-review-governance-supply.md`

## What to build

Make strict Android release dependency verification fail closed unless the AAPT2 version selected by both supported macOS and Linux build hosts has an exact SHA-256 entry.

## Acceptance criteria

- [x] Metadata records `aapt2-9.2.1-15009934-linux.jar` with SHA-256 `755f6727fb3f4cce5e319eac0f3618ed4b36b49a46d4bb2cbb6fa8e9175a54d6`.
- [x] Two independent official Google Maven URLs produce the same Linux artifact size and checksum.
- [x] A validator fixture with only the macOS AAPT2 artifact fails closed.
- [x] A validator fixture with both supported classifiers passes.
- [x] Strict macOS release assembly and all dependency-verification validators pass.
- [x] Linux assembly is claimed only if executed in an actual Linux process or equivalent container.

## Evidence

- Parent commit: `adf0712` (`build: verify Linux AAPT2 artifact`).
- Both official downloads were `2347854` bytes with SHA-256 `755f6727fb3f4cce5e319eac0f3618ed4b36b49a46d4bb2cbb6fa8e9175a54d6`.
- Missing-Linux fixture witnessed RED; missing/present classifier controls and the complete validator suite passed.
- Strict macOS release assembly passed with `45/45` tasks executed.
- No Linux runtime/container was available, so no Linux assembly is claimed.
- Independent supply-chain review approved with zero Critical, Important, or Minor findings.
- Status remains `in-progress` until Task 5 records parent-gitlink integration and final multi-agent verification.

## Blocked by

None - can start independently after the nested runtime tasks.
