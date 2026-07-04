# Manual Real-Backend Base URL Secret Routing

Status: blocked-url-input-defense-deferral
Owner: Codex
Created: 2026-07-04

## Context

The manual real-backend workflow accepts a free-form `base_url` input while also injecting the real backend verification secret. A malicious or mistaken non-testing URL could receive that verification code during a manual run.

This is a URL/host/baseURL input-defense class issue. The current runtime-remediation scope explicitly defers those defenses, so this issue is tracked but not fixed in this batch.

## Candidate Fixes

- Allowlist known testing backend origins in `.github/workflows/network-real-backend.yml`.
- Require a separate explicit confirmation secret for non-default hosts.
- Split the workflow into safe default testing runs and an intentionally privileged custom-host run.

## Acceptance Criteria

- Manual CI cannot send `MAVIO_TEST_VERIFICATION_CODE` or `MAVIO_REAL_BACKEND_VERIFICATION_CODE` to an arbitrary backend by default.
- Any custom backend path is opt-in, visible in logs without leaking the code, and covered by `Scripts/validate-network-ci-config.rb`.
