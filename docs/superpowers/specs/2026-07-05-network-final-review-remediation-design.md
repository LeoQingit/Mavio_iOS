# Network Final Review Remediation Design

## Context

The latest multi-agent review found no Critical defects in the iOS and Android network stacks. The remaining actionable findings are mostly parity, lifecycle, CI, and documentation hardening. URL, host, path, and baseURL input-defense issues remain explicitly out of scope for this remediation pass.

The remediation follows Option A:

- Fix deterministic production/runtime and CI defects now.
- Align iOS and Android observable network behavior where practical.
- Do not enable TLS pinning from an ad hoc live certificate scrape. Add a tracked blocking item for official SPKI pins and rotation policy instead.

## Goals

- Restore cross-repo CI parity signals by pointing Android's iOS fixture pin at the reviewed iOS commit.
- Close real-backend secret exposure gaps.
- Prevent iOS app logging from bypassing the framework's sanitized observation text.
- Align replay-safe file upload semantics by snapshotting iOS file uploads before replay, matching Android's immutable snapshot model.
- Resolve Android app auth-session lifecycle gaps around initial token commit and injected auth-session ownership.
- Strengthen Android workflow validators so CI gate checks are semantic rather than fragile grep hits.
- Reconcile remaining tracker/documentation drift.
- Track TLS pinning as a HITL security decision requiring official pins and rotation procedure.

## Non-Goals

- No URL, host, path, or baseURL input-defense changes.
- No production TLS pin activation without official SPKI pins, backup pins, and an agreed rotation/rollback plan.
- No broad network API redesign beyond the narrow surfaces required to close the review findings.

## Remediation Design

### Cross-Repo Pin Repair

Android's `.github/network-ci/ios-ref.txt` must point to the current reviewed iOS commit that owns the canonical `NetworkContractFixtures`. This restores the Android workflow's fixture mirror check to the current contract set.

The iOS `.github/network-ci/android-ref.txt` should continue to point at the reviewed Android code-gate commit unless a code-affecting Android commit is added during this remediation.

### Real-Backend Secret Handling

`network-real-backend.yml` must stop accepting a free-form `base_url` workflow input if that value is treated as sensitive. The workflow should read the base URL from a GitHub secret or repository/environment variable. The scripts may continue to redact base URLs in logs, but secrets must not enter GitHub run metadata through workflow inputs.

`run-real-backend-tests.sh` should register temp-file cleanup before writing verification-code content, matching the safer pattern in the cross-platform runner. Android instrumentation secret staging should use restrictive local file permissions and device-side `umask`/`chmod` where supported.

### iOS App Logger Sanitization

`AppNetworkLogger` should log through a sanitized string representation of the event, or through a small sanitizer that preserves metadata while redacting event message and diagnostic fields. Tests should prove injected URL/token-like content in event messages does not appear in logged output.

### Replay-Safe Upload File Parity

Android now snapshots replay-safe `UploadFile` content before sending, then replays the immutable snapshot. iOS should match this behavior for replayable upload-file endpoints:

- Snapshot the upload file before the first attempt for endpoints that allow replay.
- Reuse the snapshot URL for retries and 401 replay.
- Validate copy stability enough to catch mutation during snapshotting.
- Delete the snapshot on success, failure, or cancellation.
- Leave non-replayable upload-file endpoints unchanged.

This makes `ReplaySafe` easier to reason about: replay attempts use the exact bytes captured for the first attempt.

### Android App Auth Token Seed and Ownership

The app layer needs a narrow production path to commit an initial login/register token into the owned auth store after a successful auth endpoint response. This should be explicit, testable, and not require exposing `UserCore` internals. A small facade method or session API that accepts `JwtDetail` is preferred over broad store access.

Injected custom auth sessions should not be over-closed accidentally. The app-layer factory must either:

- Treat injected auth sessions as borrowed by default and not close them from the created client; or
- Enforce and document unique ownership per client.

The recommended implementation is borrowed-by-default for injected sessions, because it matches core `NetworkClient` ownership semantics and avoids surprising DI/test callers.

### Android CI Validator Hardening

Android validators should parse the workflow YAML and inspect actual job step structures. The validator must fail if the Gradle gate is only present in comments, heredocs, disabled steps, or `continue-on-error` steps.

The required Android network unit command remains:

- `--dependency-verification strict`
- `:mavio-network:check`
- `:mavio-app-networking:check`

The validator should also continue to reject `:mavio-app-networking:test` as the only app-networking task.

### Documentation and Issues

Document the intentional Android-only or platform-specific lifecycle surfaces:

- Android `closeAndDrain()` if it remains public.
- Refresh coordinator advanced API asymmetry, unless iOS is narrowed to match Android.
- Replay-safe file upload snapshot semantics once aligned.

Clean issue caveats so Android-repo notes point to the iOS repo's `.github/network-ci/android-ref.txt` when discussing the Android checkout pin.

### TLS Pinning Decision

TLS pinning remains a tracked HITL security decision. The implementation should not pin the currently observed certificate opportunistically. A future pinning issue must require:

- Official SPKI pins for current and backup keys.
- Rotation and rollback plan.
- Platform-specific failure behavior.
- Tests proving official Mavio hosts enforce pins and test/debug transports can opt out safely.

## Testing Strategy

- TDD per vertical slice.
- Prefer behavior tests through public or supported interfaces.
- Add focused tests for new auth commit/ownership behavior.
- Add iOS upload snapshot tests mirroring Android's replay-safe mutation test.
- Add workflow validator tests that prove comments/disabled steps do not satisfy Android CI gate requirements.
- Rerun targeted focused tests after each slice, then full relevant gates.

## Implementation Phases

1. Cross-repo pin and issue metadata cleanup.
2. Real-backend secret handling and temp-file cleanup.
3. iOS AppNetworkLogger sanitizer.
4. iOS replay-safe upload snapshot parity.
5. Android app auth token seed and injected-auth ownership.
6. Android CI validator YAML hardening.
7. Documentation updates and TLS pinning HITL issue.
8. Final multi-agent review and verification.

## Open HITL Decision

TLS pinning cannot be safely completed without official SPKI pins and rotation policy. This remediation will create or update a blocking issue rather than silently inventing pins.
