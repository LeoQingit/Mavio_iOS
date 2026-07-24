# Add the canonical local whole-App unit gate

Status: complete
Labels: test-automation, ios, scripts, test-trust
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-01-reconcile-plan-and-inventory.md`

## Goal

Provide one local command that runs the complete deterministic App test baseline.

## Scope

- Execute all `MavioTests`, `MavioNetwork`, `MavioTennisAnalysis`, and
  `MavioBackendSmoke` tests.
- Explicitly exclude UI, physical-device, and live-backend execution from this gate.
- Produce per-phase logs, structured results, summary, and deterministic exit status.
- Fail closed on zero tests, missing targets/results, parse failure, unexpected skip,
  or a planned suite that did not execute.

## TDD slices

1. Through the runner CLI seam, make empty/missing/incomplete XCTest evidence fail.
2. Make complete `MavioTests` structured evidence pass.
3. Add each Swift package one at a time with an equivalent discovery/execution guard.
4. Run the complete local gate.

## Verification

```bash
bash -n Scripts/run-app-unit-tests.sh
Scripts/run-app-unit-tests.sh
```

Also run explicit poison probes for zero tests and missing structured results.

## Acceptance criteria

- A single command covers all four deterministic test products.
- Known live-backend skips are explicit; unknown skips fail.
- The existing network-specific gate retains its contract.
- Logs and result bundles remain available after failure.

## Review focus

Review test trust, structured parsing, timeout/cleanup safety, and duplication with the
existing network runner.

## Implementation

- Added `Scripts/run-app-unit-tests.sh` as the independent canonical local App unit
  gate. It does not alter or call the network-specific runner.
- Added the small standard-library verifier
  `Scripts/verify-app-unit-test-evidence.rb`. Xcode discovery identifiers must exactly
  equal identifiers exported from the `.xcresult`; SwiftPM `swift test list`
  identifiers must exactly equal `<testcase>` identifiers parsed with Ruby standard
  library REXML from `swift test --xunit-output`. Stdout is retained only as a log and
  is never accepted as execution evidence.
- Missing, empty, unparsable, duplicate, disabled, zero, incomplete, extra, failed,
  or unexpectedly skipped evidence fails closed. The five opt-in App live-backend
  tests are an exact full-identifier allowlist; an unknown skip or stale allowlist
  entry fails.
- Each phase retains discovery, execution evidence, a machine-readable `summary.json`,
  and its full log under `.app-test-logs/unit/<run>/`. The App phase also retains its
  `.xcresult` and exported test-results JSON. The local artifact root is ignored so a
  gate run does not dirty the worktree.
- Each phase runs in its own timed process group. Timeout sends `TERM`, waits the
  configured grace interval, then sends `KILL`; no result or log cleanup runs on
  failure. App execution uses `-only-testing:MavioTests`, serial testing, and
  `CODE_SIGNING_ALLOWED=NO`, so the UI-testing target is not selected.

## TDD evidence

- Initial RED: `ruby Scripts/verify-app-unit-test-evidence-tests.rb` reported 8/8
  failures because the verifier CLI did not exist. Each failure exercised the public
  CLI seam, including missing results, zero discovery, incomplete execution, failure,
  unknown skip, exact allowed skip, and SwiftPM parity.
- Structured-summary RED: after adding `--summary` to the probes, 8/8 failed with
  `invalid option: --summary` before the minimal JSON summary implementation.
- GREEN: the final standard-library probe suite reports 8 runs, 29 assertions,
  0 failures/errors/skips. Explicit missing-result and zero-test poison probes report
  2 runs, 6 assertions, 0 failures because both rejected evidence as specified.

## Verification evidence (2026-07-23)

Commands:

```bash
bash -n Scripts/run-app-unit-tests.sh
ruby -c Scripts/verify-app-unit-test-evidence.rb
ruby Scripts/verify-app-unit-test-evidence-tests.rb \
  --name '/missing_structured_result|zero_discovered_tests/'
ruby Scripts/verify-app-unit-test-evidence-tests.rb
Scripts/run-app-unit-tests.sh
```

Complete gate result: PASS in 107 seconds of summed phase duration, with 2,066
discovered and executed tests, 2,061 passes, five exact live-backend skips, zero
failures, and zero unknown skips.

| Phase | Discovered | Executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` | 1,337 | 1,337 | 1,332 | 5 | 0 | 79s |
| `MavioNetwork` | 673 | 673 | 673 | 0 | 0 | 24s |
| `MavioTennisAnalysis` | 29 | 29 | 29 | 0 | 0 | 2s |
| `MavioBackendSmoke` | 27 | 27 | 27 | 0 | 0 | 2s |

Retained evidence:
`.app-test-logs/unit/20260723-094545-64000/`.

## Independent-review remediation

The first independent review did not approve stdout-derived SwiftPM evidence,
one-way skip allowlisting, destination trust, or signal cleanup. The remediation kept
the ticket at `ready-for-review` and added these fail-closed behaviors:

- SwiftPM phases now execute exactly through
  `swift test --parallel --num-workers 1 --xunit-output <xml>`. REXML classifies every
  `<testcase>` from `<failure>`, `<error>`, and `<skipped>` children; a forged passing
  stdout line cannot replace a missing XML testcase.
- Xcode's actual skipped identifier set must equal the exact five-case live-backend
  allowlist. An unknown skip, a stale allowlist entry, or an allowlisted test that
  passes instead of skipping fails.
- Both automatic and override destinations resolve to a UDID found under an available
  iOS Simulator runtime. Physical or unresolvable destinations fail before
  `xcodebuild`. The runner boots that Simulator, then clears all real-backend trigger,
  URL, verification-code/file, cleartext, default-code, and release-gate variables
  from Simulator `launchctl`, including `SIMCTL_CHILD_` forms. Host `MAVIO_*` and
  `SIMCTL_CHILD_MAVIO_*` variables are removed from test child environments without
  printing values.
- `INT` and `TERM` now terminate the active phase process group with the same
  TERM/grace/KILL policy as a timeout.
- Added `Scripts/run-app-unit-tests-tests.rb`, which drives the real runner main seam
  with fake `xcrun`, `xcodebuild`, and `swift` executables. It proves a failed phase
  does not stop later phases, logs remain, timeout and manual TERM kill children,
  physical destinations are rejected, and real-backend values do not reach child
  commands or output.

Remediation RED evidence:

- Verifier probes initially reported 4 failures: XML cases were not parsed, forged
  stdout reached zero-test handling instead of incomplete XML handling, and an
  allowlisted passing case was accepted.
- Runner probes initially reported 3 failures out of 4: later successful package
  phases lacked xUnit support, a physical destination was accepted, and manual TERM
  left the active child alive. The existing timeout process-group behavior was the
  one already-green runner slice.

Remediation GREEN commands:

```bash
bash -n Scripts/run-app-unit-tests.sh
ruby -c Scripts/verify-app-unit-test-evidence.rb
ruby -c Scripts/verify-app-unit-test-evidence-tests.rb
ruby -c Scripts/run-app-unit-tests-tests.rb
ruby Scripts/verify-app-unit-test-evidence-tests.rb
ruby Scripts/run-app-unit-tests-tests.rb
Scripts/run-app-unit-tests.sh
```

- Verifier probes: 12 runs, 43 assertions, 0 failures/errors/skips, including explicit
  SwiftPM xUnit failure and unknown-skip cases.
- Runner CLI probes: 7 runs, 41 assertions, 0 failures/errors/skips.
- Complete remediated gate: PASS with 2,066 discovered/executed, 2,061 passed,
  five exact live-backend skips, zero failures, and zero unknown skips.

| Phase | Discovered | Executed | Passed | Exact skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` | 1,337 | 1,337 | 1,332 | 5 | 0 | 81s |
| `MavioNetwork` | 673 | 673 | 673 | 0 | 0 | 48s |
| `MavioTennisAnalysis` | 29 | 29 | 29 | 0 | 0 | 7s |
| `MavioBackendSmoke` | 27 | 27 | 27 | 0 | 0 | 3s |

Remediated evidence is retained at
`.app-test-logs/unit/20260723-101006-53668/`.

### Nested discovery process-group follow-up

The specification re-review found that the internal `__run_phase` branch ran before
signal traps were installed. Simulator discovery also called `run_with_timeout` from
a command-substitution shell, so its private process group was not owned by the
internal phase's `ACTIVE_PROCESS_GROUP_PID`.

- RED: a runner-main probe made fake `xcrun simctl list` start and wait for a child,
  then sent TERM to the main runner. The probe failed with the recorded discovery
  child still alive.
- GREEN: INT/TERM traps are now installed before dispatching `__run_phase`, and
  Simulator discovery/resolution returns through phase-owned variables instead of
  wrapping its timeout in command substitution. The internal phase trap therefore
  terminates the nested discovery process group; the parent trap can safely finish
  its own TERM/grace/KILL sequence.
- Final verification: verifier probes remain 12 runs / 43 assertions; runner CLI
  probes now report 6 runs / 38 assertions, with zero failures/errors/skips.
  `bash -n` and `git diff --check` pass. The full test commands and evidence formats
  were unchanged, so the already-recorded 2,066-test real gate was not rerun for this
  signal-ownership-only follow-up.

### Single-delivery signal follow-up

The standards re-review found a final signal race: termination sent both a process
group signal and an unconditional direct signal to the group leader, while the signal
handler restored INT/TERM defaults during its cleanup window.

- RED: a temporary nested discovery review probe exported a Bash `kill` observation seam and
  recorded the fake discovery group leader PID. The old runner emitted both
  `-TERM -- -<leader>` and `-TERM <leader>`; the no-direct-TERM assertion failed.
- GREEN: `terminate_timed_out_process` now sends TERM or KILL to the process group and
  falls back to the leader PID only when the group signal syscall fails. The focused
  leader probe passes with exactly one group TERM and zero direct TERM calls, while
  the nested discovery child is still removed.
- During cleanup, `handle_signal` installs `trap '' INT TERM`, so repeated INT/TERM is
  ignored until the handler exits with 130/143 instead of restoring a default action
  that can interrupt cleanup. A focused standards probe protects this source-level
  invariant.
- Focused verification passed: leader single-delivery probe 1 run / 4 assertions;
  repeated-signal trap probe 1 run / 2 assertions; verifier behavior is unchanged.
  `bash -n` and `git diff --check` pass. The real gate was not rerun because test
  selection, commands, and evidence parsing are unchanged. The exported `kill`
  monkeypatch and signal-count probe were removed after the final process-ownership
  convergence; current probes use real runner signals only.

### Discovery process-group elimination

The final specification review identified a parent/internal grace race that could
still orphan discovery: both handlers used the same grace, so the parent could KILL
the internal phase while that phase was waiting to KILL a TERM-ignoring nested
discovery group.

- RED: the main-seam probe made fake Simulator discovery leader and child ignore
  TERM, then used the exported `kill` observation seam to delay the internal nested
  TERM path. The parent completed while the recorded discovery child remained alive.
- GREEN: `list_ios_simulators` no longer calls `run_with_timeout` and therefore does
  not create a discovery process group. It runs `xcrun simctl list` synchronously in
  the internal phase group. There is no independent discovery timeout; the enclosing
  `MAVIO_APP_TEST_TIMEOUT_SECONDS` phase timeout owns TERM/grace/KILL for the phase,
  discovery leader, and discovery child, even when discovery ignores TERM. Simulator
  resolution remains outside command substitution.
- Current main-seam probes contain no exported `kill` monkeypatch, kill log, watchdog,
  or nested process-group assertion. A fake discovery leader and child both ignore
  TERM; phase timeout must return nonzero, remove both PIDs, and preserve the phase log.
- Final verification: verifier 12 runs / 43 assertions and runner 7 runs / 41
  assertions, all with zero failures/errors/skips. The runner suite completed three
  consecutive times with exit 0 (28.0s, 25.0s, and 24.0s). `bash -n`, Ruby syntax, and
  `git diff --check` pass. This changes only discovery process ownership and preserves
  test selection/evidence, so the 2,066-test real gate was not rerun.

## Final review result

Independent Spec and Standards reviews passed with no unresolved P0-P3 findings.
The canonical gate executed 2,066/2,066 discovered tests with 2,061 passes, five
exact live-backend skips, zero failures, and zero unknown skips. P0-03 may start.
