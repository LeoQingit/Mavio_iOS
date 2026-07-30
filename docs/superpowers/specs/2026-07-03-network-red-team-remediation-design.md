# Network Red-Team Remediation Design

Status: approved by immediate execution request

## Context

The latest ten-agent review found no Critical or High issues, but it did find runtime, cleanup, CI, and test-signal gaps that should be closed before this branch is considered ready. URL, host, path, and baseURL input-defense items remain explicitly out of scope.

## Design

1. Android OkHttp callback fatal `Throwable` handling must never strand a suspended caller. Fatal JVM errors should still reach the caller as fatal errors, but the transport must unregister the active call and resume the coroutine instead of letting the callback thread die.
2. Real-backend scripts must not leak or strand secrets on timeout. Avoid nested equal-budget timeouts for child phases, remove daemon-backed Gradle execution from scripted timeout paths, fix Android app-private secret-file push quoting, and run cleanup from the parent process when a child phase times out.
3. CI hardening should be concrete and low-risk: validate executable Gradle wrapper scripts, set workflow token permissions to read-only, add behavioral redaction probes for timeout command rendering, and make fixture mirror tests fail under strict external fixture mode.
4. Test stability fixes should make failures fast and deterministic: loosen overly tight iOS queue-progress waits or use deterministic draining, and add local timeout guards around Android cancellation coordination.
5. Larger supply-chain version-policy decisions are tracked separately. AGP/KGP/Gradle matrix alignment and full Gradle dependency verification are real issues, but they are version-governance tasks and should not be casually changed inside runtime remediation.

## Testing

Use TDD per finding:

- Add a red Android transport test for fatal `Throwable` from response body collection.
- Add shell/Ruby probes for timeout redaction and Android secret push quoting.
- Add static CI validation for `--no-daemon`, wrapper scripts, and workflow permissions.
- Add focused tests or validations for fixture mirror strict mode and cancellation-test timeouts.
- Run focused Swift/Kotlin tests, script syntax, wrapper validation, fixture diff, and CI config validation.

## Out Of Scope

- URL, host, path, and baseURL input-defense.
- Broad dependency upgrades/downgrades unless needed to keep current tests green.
- Real device/backend HITL execution without a connected device and explicit backend credentials.
