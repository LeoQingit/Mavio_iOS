Status: complete
Label: complete

## What to build

Harden real-backend runners so timeout and process-kill paths do not strand Android app-private verification-code files or iOS simulator secret environment values.

## Acceptance criteria

- [x] Scripted Gradle invocations wrapped by timeouts use `--no-daemon`.
- [x] Android app-private verification-code push writes the file with correct shell quoting.
- [x] Parent timeout paths no longer preempt child script cleanup before Android secret-file and iOS simulator-env traps can run.
- [x] iOS smoke cleanup tries both updated and original passwords after token cleanup failure.
- [x] Shell syntax and CI validation pass.

## Blocked by

None - can start immediately.

## Completion notes

- Let child real-backend scripts own their long-running timeout/cleanup path instead of applying an equal outer phase timeout that could kill cleanup traps first.
- Restored a bounded outer phase timeout with `MAVIO_PHASE_CLEANUP_GRACE_SECONDS` so phase calls remain bounded while cleanup has a grace window.
- Added `--no-daemon` to scripted Gradle invocations that run under timeout wrappers.
- Fixed Android `run-as ... sh -c` quoting so the verification code is written to the app-private file, and routed app-private mkdir/write/delete operations through a short timeout helper.
- Updated iOS backend-smoke cleanup to try deletion with the updated password first and then the original password.

## Verification

- `bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh` passed.
- `ruby Scripts/validate-network-ci-config.rb` passed and now checks phase timeout shape, Android secret ADB timeout routing, timeout command redaction, and `--no-daemon` Gradle invocations.
- Real-backend script review initially found P1 ignored phase timeout and P2 unbounded Android secret ADB operations; both were fixed by restoring outer timeout with cleanup grace and wrapping app-private `run-as` operations.
