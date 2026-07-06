# Manual Real-Backend Base URL Secret Routing

Status: complete
Label: complete
Owner: Codex
Created: 2026-07-04

## Context

This issue originally tracked a now-removed manual real-backend workflow input that could combine a caller-selected backend URL with the real backend verification secret.

The closing implementation is recorded in `docs/superpowers/issues/2026-07-05-final-review-phase-2-real-backend-secrets.md`. Current `network-real-backend.yml` reads the backend URL from repository-controlled environment only, and `Scripts/validate-network-ci-config.rb` rejects any reintroduced `base_url` workflow dispatch input.

## Completion notes

- Superseded by the real-backend secret routing hardening completed on 2026-07-05.
- Remaining URL/host/baseURL input-defense work stays tracked by `docs/superpowers/issues/2026-06-28-network-deferred-url-input-defense-backlog.md`, not by this workflow-input issue.

## Acceptance Criteria

- [x] Manual CI cannot send `MAVIO_TEST_VERIFICATION_CODE` or `MAVIO_REAL_BACKEND_VERIFICATION_CODE` to an arbitrary workflow-dispatch `base_url` by default.
- [x] `Scripts/validate-network-ci-config.rb` guards against reintroducing the removed workflow input.
