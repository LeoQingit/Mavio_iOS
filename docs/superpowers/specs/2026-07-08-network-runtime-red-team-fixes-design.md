# Network Runtime Red-Team Fixes Design

## Scope

This batch closes three runtime hardening findings from the July 8 red-team review:

1. Android replay-safe upload file snapshots must not delete active snapshots owned by concurrent requests.
2. Android auth fallback semantics must stay aligned with the iOS fact standard: unknown refresh failure plus an old token falls back for the current request, and terminal 401 decides logout.
3. iOS shell helpers that create private Gradle homes must clean them on normal failure and interruption.

URL, host, path, and baseURL input-defense work remains out of scope.

## Design

### Android Upload Replay Snapshots

`UploadFileReplayGuard.capture()` may clean old framework-owned snapshot directories before creating a new snapshot. The cleanup must be conservative: it may delete marked directories that are clearly stale, but it must not delete fresh marked directories because those may belong to another in-flight upload.

The implementation will make stale cleanup age-based again. A marked directory is eligible for deletion only when its marker, body snapshot, or directory timestamp is older than a 24-hour threshold. Fresh marked directories are preserved. Each request still deletes its own captured snapshot in `cleanup()`.

### Android Auth Fallback

The production `CoordinatedAuthSession` path already carries fallback context through `AuthSessionReuseRefreshFailure`. The fix will keep that light design and avoid a heavier auth state machine.

For custom/plain auth integration, the framework should not assert that every unknown refresh failure must immediately report logout. Instead, tests and behavior should reflect the same rule: fallback is allowed only when an old token is available; without one, the error remains terminal.

### Gradle Helper Cleanup

iOS scripts create private `HOME` and `GRADLE_USER_HOME` for Android Gradle calls. These directories should be cleaned even when a command fails or is interrupted. The helper will install a narrowly scoped cleanup trap around the Gradle invocation and restore any previous trap behavior when practical.

## Testing

- Add an Android unit test proving fresh marked upload snapshot directories survive a new capture.
- Add/adjust Android auth tests so unknown refresh failure with fallback token does not report immediately, and fallback 401 reports once.
- Add shell/validator coverage for Gradle helper cleanup behavior where feasible, plus `bash -n` validation for changed scripts.

## Non-Goals

- No Gemini memory-backed upload hard cap.
- No broad auth state-machine rewrite.
- No changes to URL/host/path/baseURL validation.
