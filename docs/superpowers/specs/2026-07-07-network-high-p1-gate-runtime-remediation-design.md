# Network High/P1 Gate and Runtime Remediation Design

## Goal

Close the latest High/P1 review findings that allow CI gates to pass without proving the intended checks ran, and fix the iOS proactive refresh path that can skip auth invalidation for non-`NetworkError` failures.

## Scope

This pass covers:

- Android GitHub Actions identity validation.
- Android Gradle dependency verification hardening.
- iOS network CI validator self-bypass hardening.
- iOS and Android test-execution truthfulness gates.
- iOS proactive auth refresh failure reporting.
- Local JDK 17 availability for Android Gradle validation.

This pass does not change URL, host, path, or baseURL input-defense behavior. P2 observability and close-race issues remain separate follow-ups unless they are needed to verify a P1.

## Design

### CI Step Identity

Workflow validators must validate exact commands and exact trusted action identities. A 40-character SHA alone is not sufficient because an attacker-controlled action at a pinned SHA can run before local validators and read action inputs. The Android validator will allowlist the action owners/repositories used by the workflow, not just the ref shape.

### Persistent Environment Mutation

CI workflows should not contain arbitrary language invocations capable of writing `$GITHUB_ENV`, `$GITHUB_PATH`, or `BASH_ENV` before protected gates. Instead of trying to recognize every string-concatenation form, validators will use a tighter workflow shape:

- protected jobs may run only explicitly allowed commands;
- non-allowed shell steps cannot appear before protected Gradle or coverage gates;
- validator steps must be exact commands, not strings that merely contain the command.

### Gradle Invocation Parsing

Gradle invocation detection must treat any shell whitespace after `./gradlew` as an invocation, including tabs. Any Gradle command not matching the one exact allowlisted strict command is rejected. Failure-masking suffixes such as `|| true`, `&& true`, and `; true` are rejected.

### Dependency Verification Metadata

Gradle verification metadata must not contain `trusted-artifacts` or `trust` rules. Required components must be real components under the Gradle metadata components section, and checksum verification must remain artifact-specific.

### Test Execution Truthfulness

Unit and real-backend gates must prove tests executed and did not merely skip or print matching strings:

- Android unit CI must have a post-test JUnit XML execution gate for both modules.
- iOS app XCTest phases must parse result bundles or equivalent structured output to reject all-skip runs.
- real-backend XCTest execution proof must use structured result data rather than log grep.
- Android real-backend JUnit guard must reject matching testcases with `failure` or `error` children.

### iOS Proactive Refresh Failure Reporting

The proactive refresh path must report `AuthSessionReuseRefreshFailure` using the same `shouldNotifyRefreshFailure` decision used by explicit refresh. Non-`NetworkError` refresh failures that occur while no usable token exists must still flow to session invalidation.

## Local Java

Homebrew `openjdk@17` is the local Gradle runtime. Commands should run with:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
```

## Acceptance Criteria

- Android workflow action refs are restricted to known trusted action repositories and full SHAs.
- Android validator rejects tab-separated unapproved Gradle invocations.
- Android metadata validator rejects `trusted-artifacts` and `trust`.
- iOS validator rejects no-op validator steps and conditional Android checkout in required CI jobs.
- iOS validator rejects failure-masked Android Gradle invocations.
- Android unit gate proves relevant JUnit tests executed.
- iOS unit and real-backend gates reject skipped or log-forged XCTest execution.
- Android real-backend JUnit parser rejects failed/error testcases.
- iOS proactive refresh reports non-`NetworkError` reuse-refresh failures consistently with explicit refresh.
