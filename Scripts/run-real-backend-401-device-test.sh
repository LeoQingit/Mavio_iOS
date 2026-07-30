#!/usr/bin/env bash
set -euo pipefail

SCHEME="Mavio"
TEST_IDENTIFIER="MavioTests/RealBackendSessionUITests/testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers"
DEVICE_ID="${MAVIO_REAL_BACKEND_DEVICE_ID:-}"

if [[ -z "$DEVICE_ID" ]]; then
  printf "error: MAVIO_REAL_BACKEND_DEVICE_ID is required; select the connected, unlocked Leo iPhone UDID.\n" >&2
  exit 2
fi

if [[ "${MAVIO_RELEASE_GATE:-}" == "1" ]]; then
  printf "error: this fixed-code physical-device checkpoint is for local manual verification, not a release gate.\n" >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo_root="$(dirname "$script_dir")"
project="$repo_root/Mavio.xcodeproj"

if [[ ! -d "$project" ]]; then
  printf "error: Mavio.xcodeproj was not found beside Scripts.\n" >&2
  exit 2
fi

build_root="$(mktemp -d "${TMPDIR:-/tmp}/mavio-real-backend-401-device-build.XXXXXX")"
cleanup() {
  rm -rf "$build_root"
}
trap cleanup EXIT

result_root="${MAVIO_REAL_BACKEND_DEVICE_RESULT_DIR:-${TMPDIR:-/tmp}/mavio-real-backend-401-device-results}"
mkdir -p "$result_root"
timestamp="$(date +%Y%m%d-%H%M%S)"
result_bundle="$result_root/RealBackend401Device-$timestamp.xcresult"

if [[ -e "$result_bundle" ]]; then
  printf "error: result bundle already exists; choose another MAVIO_REAL_BACKEND_DEVICE_RESULT_DIR.\n" >&2
  exit 2
fi

printf "Building signed 401 checkpoint for the selected physical device\n"
xcodebuild build-for-testing \
  -hideShellScriptEnvironment \
  -project "$project" \
  -scheme "$SCHEME" \
  -destination "id=$DEVICE_ID" \
  -derivedDataPath "$build_root/DerivedData" \
  -only-testing:"$TEST_IDENTIFIER" \
  -parallel-testing-enabled NO

shopt -s nullglob
xctestrun_candidates=("$build_root"/DerivedData/Build/Products/*iphoneos*.xctestrun)
shopt -u nullglob
if [[ "${#xctestrun_candidates[@]}" -ne 1 ]]; then
  printf "error: expected exactly one iphoneos xctestrun, found %s.\n" "${#xctestrun_candidates[@]}" >&2
  exit 1
fi

source_xctestrun="${xctestrun_candidates[0]}"
injected_xctestrun="${source_xctestrun%.xctestrun}-real401.xctestrun"
cp "$source_xctestrun" "$injected_xctestrun"

/usr/bin/plutil -insert MavioTests.EnvironmentVariables.MAVIO_RUN_REAL_BACKEND_TESTS \
  -string 1 "$injected_xctestrun"
/usr/bin/plutil -insert MavioTests.EnvironmentVariables.MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE \
  -string 1 "$injected_xctestrun"

printf "Running real-backend 401 checkpoint on the selected physical device\n"
xcodebuild test-without-building \
  -hideShellScriptEnvironment \
  -xctestrun "$injected_xctestrun" \
  -destination "id=$DEVICE_ID" \
  -only-testing:"$TEST_IDENTIFIER" \
  -parallel-testing-enabled NO \
  -resultBundlePath "$result_bundle"

xcrun xcresulttool get test-results tests --path "$result_bundle" --compact |
  ruby "$script_dir/verify-real-backend-401-device-result.rb"

printf "Physical-device real-backend 401 checkpoint: PASS tests=1 skipped=0 failed=0\n"
printf "Result bundle: %s\n" "$result_bundle"
