# Gradle Strict Argv Validator

Status: complete

## What to build

Make iOS and Android CI validators require `--dependency-verification strict` on the actual executed `./gradlew` invocation, not in later shell text.

## Acceptance criteria

- [x] Android validator rejects `./gradlew --no-daemon :mavio-network:check :mavio-app-networking:check; echo "--dependency-verification strict"`.
- [x] iOS validator rejects the same spoofing pattern in scripts it audits.
- [x] Existing valid Gradle invocations still pass.
- [x] Existing checks for no `set +e`, no pipes, no `continue-on-error`, and required network tasks remain intact.

## Verification

- `bash Scripts/validate-gradle-dependency-verification-tests.sh`
- `ruby Scripts/validate-network-ci-config.rb`

## Blocked by

None - can start immediately.
