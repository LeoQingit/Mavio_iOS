Status: ready-for-agent

## What to build

Fix the latest dual-platform network review findings without changing deferred URL/host/path/baseURL input-defense scope and without changing the agreed terminal-refresh cancellation-winning policy.

## Acceptance criteria

- [ ] Remote branch-protection verifiers parse default-branch CODEOWNERS with GitHub last-match-wins semantics.
- [ ] Android network internal auth/commit hooks are not callable from Java production consumers.
- [ ] Shared fixtures have synchronized count and timeout-budget assertions on iOS and Android.
- [ ] Android proactive refresh failure reporting preserves the primary auth failure when cleanup/handler code throws.
- [ ] Android debug-only factories and `debug` profile cannot produce production artifacts through public Kotlin APIs or unguarded Gradle tasks.
- [ ] iOS auth lifecycle close-window and required-test gates explicitly cover the current intended behavior.
- [ ] Android core/app checks and branch-protection verifier probes pass; iOS validation limitations are documented when blocked by dirty local state.

## Blocked by

None - can start immediately.
