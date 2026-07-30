#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
TEST_TIMEOUT_SECONDS="${MAVIO_APP_TEST_TIMEOUT_SECONDS:-3600}"
TERMINATION_GRACE_SECONDS="${MAVIO_APP_TEST_TERMINATION_GRACE_SECONDS:-15}"
LOG_DIR="${MAVIO_APP_TEST_LOG_DIR:-$IOS_REPO/.app-test-logs/unit/$(date +%Y%m%d-%H%M%S)-$$}"
COVERAGE_ENABLED="${MAVIO_APP_ENABLE_COVERAGE:-0}"
VERIFIER="$SCRIPT_DIR/verify-app-unit-test-evidence.rb"
INVENTORY_VALIDATOR="$SCRIPT_DIR/validate-app-automation-plan.rb"
INVENTORY_EVIDENCE="$IOS_REPO/docs/app-automation-test-inventory.json"

phase_names=()
phase_statuses=()
phase_durations=()
phase_logs=()
ACTIVE_PROCESS_GROUP_PID=""
SIGNAL_HANDLING=0
IOS_SIMULATOR_DEVICES_FILE=""
RESOLVED_IOS_SIMULATOR_ID=""

validate_positive_integer() {
  local name="$1"
  local value="$2"
  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "error: %s must be a positive integer, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

validate_binary_flag() {
  local name="$1"
  local value="$2"
  if [[ "$value" != "0" && "$value" != "1" ]]; then
    printf "error: %s must be 0 or 1, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

validate_inventory_snapshot() {
  local checkpoint="$1"
  local log_file="$LOG_DIR/$checkpoint/inventory-validation.log"
  local status
  mkdir -p "$(dirname "$log_file")"

  if [[ ! -f "$INVENTORY_VALIDATOR" ]]; then
    printf "error: missing inventory validator: %s\n" "$INVENTORY_VALIDATOR" >"$log_file"
    cat "$log_file" >&2
    return 1
  fi
  if [[ ! -f "$INVENTORY_EVIDENCE" ]]; then
    printf "error: missing inventory evidence: %s\n" "$INVENTORY_EVIDENCE" >"$log_file"
    cat "$log_file" >&2
    return 1
  fi
  if ! command -v ruby >/dev/null 2>&1; then
    printf "error: ruby is required for inventory validation\n" >"$log_file"
    cat "$log_file" >&2
    return 1
  fi

  set +e
  ruby --disable=gems "$INVENTORY_VALIDATOR" \
    --root "$IOS_REPO" \
    --evidence "$INVENTORY_EVIDENCE" \
    >"$log_file" 2>&1
  status="$?"
  set -e
  if [[ "$status" -ne 0 ]]; then
    printf "FAIL inventory fingerprint %s status=%s\n" "$checkpoint" "$status" >&2
    tail -n 80 "$log_file" >&2 || true
    return "$status"
  fi

  printf "PASS inventory fingerprint %s\n" "$checkpoint"
  tail -n 1 "$log_file" || true
}

validate_inventory_preflight() {
  local marker_dir="$LOG_DIR/preflight"
  local marker="$marker_dir/inventory-validation.success"
  local marker_tmp="$marker.tmp.$$"
  mkdir -p "$marker_dir"
  rm -f "$marker" "$marker_tmp"
  validate_inventory_snapshot preflight || return "$?"
  printf "validated\n" >"$marker_tmp"
  mv "$marker_tmp" "$marker"
}

validate_inventory_postflight() {
  validate_inventory_snapshot postflight
}

quote_command() {
  local quoted=()
  local arg
  for arg in "$@"; do
    printf -v arg "%q" "$arg"
    quoted+=("$arg")
  done
  printf "%s" "${quoted[*]}"
}

terminate_timed_out_process() {
  local pid="$1"
  if ! kill -TERM -- "-$pid" 2>/dev/null; then
    kill -TERM "$pid" 2>/dev/null || true
  fi
  sleep "$TERMINATION_GRACE_SECONDS"
  if ! kill -KILL -- "-$pid" 2>/dev/null; then
    kill -KILL "$pid" 2>/dev/null || true
  fi
  wait "$pid" 2>/dev/null || true
  if [[ "$ACTIVE_PROCESS_GROUP_PID" == "$pid" ]]; then
    ACTIVE_PROCESS_GROUP_PID=""
  fi
}

handle_signal() {
  local signal="$1"
  local status=143
  [[ "$signal" == "INT" ]] && status=130
  [[ "$SIGNAL_HANDLING" -eq 0 ]] || exit "$status"
  SIGNAL_HANDLING=1
  trap '' INT TERM
  if [[ -n "$ACTIVE_PROCESS_GROUP_PID" ]]; then
    terminate_timed_out_process "$ACTIVE_PROCESS_GROUP_PID"
  fi
  exit "$status"
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift
  local pid start now status

  /usr/bin/perl -e 'setpgrp(0, 0) or die "setpgrp: $!\n"; exec @ARGV or die "exec @ARGV: $!\n";' "$@" &
  pid="$!"
  ACTIVE_PROCESS_GROUP_PID="$pid"
  start="$(date +%s)"
  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      printf "error: command timed out after %ss: %s\n" "$timeout_seconds" "$(quote_command "$@")" >&2
      terminate_timed_out_process "$pid"
      return 124
    fi
    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  ACTIVE_PROCESS_GROUP_PID=""
  set -e
  return "$status"
}

phase_slug() {
  printf "%s" "$1" | tr -cs '[:alnum:]_.-' '_'
}

record_phase() {
  phase_names+=("$1")
  phase_statuses+=("$2")
  phase_durations+=("$3")
  phase_logs+=("$4")
}

run_phase() {
  local name="$1"
  local function_name="$2"
  local slug log_file start finish status
  slug="$(phase_slug "$name")"
  log_file="$LOG_DIR/$slug/run.log"
  mkdir -p "$(dirname "$log_file")"

  printf "\n==> %s\n" "$name"
  printf "Log: %s\n" "$log_file"
  start="$(date +%s)"
  set +e
  run_with_timeout "$TEST_TIMEOUT_SECONDS" "$BASH" "$0" __run_phase "$function_name" >"$log_file" 2>&1
  status="$?"
  set -e
  finish="$(date +%s)"

  if [[ "$status" -eq 0 ]]; then
    printf "PASS %s (%ss)\n" "$name" "$((finish - start))"
    tail -n 1 "$log_file" || true
    record_phase "$name" "PASS" "$((finish - start))" "$log_file"
  else
    printf "FAIL %s status=%s (%ss)\n" "$name" "$status" "$((finish - start))" >&2
    printf "Last log lines from %s:\n" "$log_file" >&2
    tail -n 80 "$log_file" >&2 || true
    record_phase "$name" "FAIL" "$((finish - start))" "$log_file"
  fi
  return "$status"
}

list_ios_simulators() {
  IOS_SIMULATOR_DEVICES_FILE="$LOG_DIR/ios-simulator-discovery.json"
  xcrun simctl list -j devices available >"$IOS_SIMULATOR_DEVICES_FILE"
}

find_ios_simulator_id() {
  local devices_file="$1"
  ruby -rjson -e '
    runtimes = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices", {})
    devices = runtimes.select { |runtime, _devices| runtime.include?("SimRuntime.iOS-") }.values.flatten
    iphones = devices.select { |device| device["isAvailable"] != false && device["name"].to_s.include?("iPhone") }
    preferred = ENV["MAVIO_IOS_TEST_SIMULATOR_NAME"]
    selected =
      (preferred && iphones.find { |device| device["name"] == preferred }) ||
      iphones.find { |device| device["state"] == "Booted" } ||
      iphones.find { |device| device["name"] == "iPhone 17" } ||
      iphones.first
    abort "error: no available iPhone simulator found" unless selected
    puts selected.fetch("udid")
  ' "$devices_file"
}

simulator_id_from_override() {
  ruby -e '
    fields = ARGV.fetch(0).split(",").map { |field| field.split("=", 2).map(&:strip) }.to_h
    identifier = fields["id"]
    abort "error: MAVIO_IOS_TEST_DESTINATION must include an exact Simulator id" if identifier.to_s.empty?
    puts identifier
  ' "$1"
}

validate_ios_simulator_id() {
  ruby -rjson -e '
    runtimes = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices", {})
    devices = runtimes.select { |runtime, _devices| runtime.include?("SimRuntime.iOS-") }.values.flatten
    selected = devices.find { |device| device["udid"] == ARGV.fetch(1) && device["isAvailable"] != false }
    abort "error: requested destination is not an available iOS Simulator UDID" unless selected
  ' "$1" "$2"
}

resolve_ios_simulator_id() {
  local devices_file simulator_id
  list_ios_simulators
  devices_file="$IOS_SIMULATOR_DEVICES_FILE"
  if [[ -n "${MAVIO_IOS_TEST_DESTINATION:-}" ]]; then
    simulator_id="$(simulator_id_from_override "$MAVIO_IOS_TEST_DESTINATION")"
  else
    simulator_id="$(find_ios_simulator_id "$devices_file")"
  fi
  validate_ios_simulator_id "$devices_file" "$simulator_id"
  RESOLVED_IOS_SIMULATOR_ID="$simulator_id"
}

real_backend_environment_names() {
  cat <<'EOF'
MAVIO_RUN_REAL_BACKEND_TESTS
MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS
MAVIO_REAL_BACKEND_BASE_URL
MAVIO_REAL_BACKEND_VERIFICATION_CODE
MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE
MAVIO_TEST_BASE_URL
MAVIO_TEST_VERIFICATION_CODE
MAVIO_TEST_VERIFICATION_CODE_FILE
MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE
MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND
MAVIO_RELEASE_GATE
MAVIO_PARENT_SECRET_CLEANUP_MARKERS
MAVIO_SIMULATOR_SECRET_CLEANUP
EOF
}

prepare_ios_simulator() {
  local simulator_id="$1"
  local name
  xcrun simctl bootstatus "$simulator_id" -b
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    xcrun simctl spawn "$simulator_id" launchctl unsetenv "$name"
    xcrun simctl spawn "$simulator_id" launchctl unsetenv "SIMCTL_CHILD_$name"
  done < <(real_backend_environment_names)
}

run_with_clean_test_environment() {
  local environment_args=(env -u SKIP_COMPILE_PROBES)
  local name
  while IFS= read -r name; do
    case "$name" in
      MAVIO_*|SIMCTL_CHILD_MAVIO_*) environment_args+=(-u "$name") ;;
    esac
  done < <(compgen -e)
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    environment_args+=(-u "$name" -u "SIMCTL_CHILD_$name")
  done < <(real_backend_environment_names)
  "${environment_args[@]}" "$@"
}

app_live_backend_skip_identifiers() {
  cat <<'EOF'
MavioTests/RealBackendLifecycleTests/testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle()
MavioTests/RealBackendAutoRefreshTests/testProactiveRefreshFreshTokenSingleFlightAndReuse()
MavioTests/RealBackendForcedLogoutReloginTests/testInvalidatedSessionsForceLogoutAndCanRelogin()
MavioTests/RealBackendSessionUITests/testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()
MavioTests/RealBackendSessionUITests/testExtendedRegistrationLoginAndPasswordResetFlows()
EOF
}

phase_mavio_tests() {
  local phase_dir="$LOG_DIR/MavioTests"
  local discovery="$phase_dir/discovery.json"
  local result_bundle="$phase_dir/MavioTests.xcresult"
  local results="$phase_dir/results.json"
  local summary="$phase_dir/summary.json"
  local destination simulator_id
  local verifier_args=()
  local execution_args=(CODE_SIGNING_ALLOWED=NO)
  local identifier
  mkdir -p "$phase_dir"
  resolve_ios_simulator_id
  simulator_id="$RESOLVED_IOS_SIMULATOR_ID"
  prepare_ios_simulator "$simulator_id"
  destination="id=$simulator_id"
  printf "Destination: %s\n" "$destination"
  if [[ "$COVERAGE_ENABLED" == "1" ]]; then
    execution_args=(-enableCodeCoverage YES "${execution_args[@]}")
  fi

  run_with_clean_test_environment \
    xcodebuild test \
      -project "$IOS_REPO/Mavio.xcodeproj" \
      -scheme Mavio \
      -destination "$destination" \
      -only-testing:MavioTests \
      -enumerate-tests \
      -test-enumeration-style flat \
      -test-enumeration-format json \
      -test-enumeration-output-path "$discovery" \
      CODE_SIGNING_ALLOWED=NO

  ruby "$VERIFIER" \
    --kind xcode \
    --phase MavioTests \
    --discovery "$discovery" \
    --discovery-only

  execution_args=(
    test
    -project "$IOS_REPO/Mavio.xcodeproj"
    -scheme Mavio
    -destination "$destination"
    -only-testing:MavioTests
    -parallel-testing-enabled NO
    -resultBundlePath "$result_bundle"
    "${execution_args[@]}"
  )
  run_with_clean_test_environment xcodebuild "${execution_args[@]}"

  xcrun xcresulttool get test-results tests --path "$result_bundle" --compact >"$results"
  while IFS= read -r identifier; do
    [[ -n "$identifier" ]] && verifier_args+=(--allow-skip "$identifier")
  done < <(app_live_backend_skip_identifiers)
  ruby "$VERIFIER" \
    --kind xcode \
    --phase MavioTests \
    --discovery "$discovery" \
    --results "$results" \
    --summary "$summary" \
    "${verifier_args[@]}"
}

run_swiftpm_phase() {
  local phase="$1"
  local package_path="$2"
  local phase_dir="$LOG_DIR/$phase"
  local discovery="$phase_dir/discovery.txt"
  local results="$phase_dir/results.xml"
  local run_log="$phase_dir/swift-test.log"
  local summary="$phase_dir/summary.json"
  mkdir -p "$phase_dir"

  run_with_clean_test_environment swift test --package-path "$IOS_REPO/$package_path" list >"$discovery"
  ruby "$VERIFIER" \
    --kind swiftpm \
    --phase "$phase" \
    --discovery "$discovery" \
    --discovery-only
  run_with_clean_test_environment \
    swift test --parallel --num-workers 1 --xunit-output "$results" --package-path "$IOS_REPO/$package_path" \
      >"$run_log" 2>&1
  cat "$run_log"
  ruby "$VERIFIER" \
    --kind swiftpm \
    --phase "$phase" \
    --discovery "$discovery" \
    --results "$results" \
    --log "$run_log" \
    --summary "$summary"
}

phase_mavio_network() {
  run_swiftpm_phase MavioNetwork Packages/MavioNetwork
}

phase_mavio_tennis_analysis() {
  run_swiftpm_phase MavioTennisAnalysis Packages/MavioTennisAnalysis
}

phase_mavio_backend_smoke() {
  run_swiftpm_phase MavioBackendSmoke Tools/MavioBackendSmoke
}

print_summary() {
  local status=0
  local index
  {
    printf "\n== App unit test summary ==\n"
    printf "Repo: %s\n" "$IOS_REPO"
    printf "Logs: %s\n" "$LOG_DIR"
    for index in "${!phase_names[@]}"; do
      printf "%-24s %-5s %5ss %s\n" \
        "${phase_names[$index]}" \
        "${phase_statuses[$index]}" \
        "${phase_durations[$index]}" \
        "${phase_logs[$index]}"
      [[ "${phase_statuses[$index]}" == "PASS" ]] || status=1
    done
  } | tee "$LOG_DIR/summary.txt"
  return "$status"
}

run_main() {
  local status=0
  validate_positive_integer MAVIO_APP_TEST_TIMEOUT_SECONDS "$TEST_TIMEOUT_SECONDS"
  validate_positive_integer MAVIO_APP_TEST_TERMINATION_GRACE_SECONDS "$TERMINATION_GRACE_SECONDS"
  validate_binary_flag MAVIO_APP_ENABLE_COVERAGE "$COVERAGE_ENABLED"
  [[ -f "$VERIFIER" ]] || { printf "error: missing evidence verifier: %s\n" "$VERIFIER" >&2; return 1; }
  mkdir -p "$LOG_DIR"
  export MAVIO_APP_TEST_LOG_DIR="$LOG_DIR"
  validate_inventory_preflight

  printf "Mavio whole-App deterministic unit gate\n"
  printf "Repo: %s\n" "$IOS_REPO"
  printf "Logs: %s\n" "$LOG_DIR"

  run_phase MavioTests phase_mavio_tests || status=1
  run_phase MavioNetwork phase_mavio_network || status=1
  run_phase MavioTennisAnalysis phase_mavio_tennis_analysis || status=1
  run_phase MavioBackendSmoke phase_mavio_backend_smoke || status=1
  if [[ "$status" -eq 0 ]]; then
    validate_inventory_postflight || status=1
  fi
  print_summary || status=1
  return "$status"
}

trap 'handle_signal INT' INT
trap 'handle_signal TERM' TERM

if [[ "${1:-}" == "__validate_inventory" ]]; then
  [[ "$#" -eq 1 ]] || { printf "error: invalid inventory validation invocation\n" >&2; exit 2; }
  mkdir -p "$LOG_DIR"
  validate_inventory_preflight
  exit "$?"
fi

if [[ "${1:-}" == "__run_phase" ]]; then
  [[ "$#" -eq 2 ]] || { printf "error: invalid internal phase invocation\n" >&2; exit 2; }
  mkdir -p "$LOG_DIR"
  validate_inventory_preflight
  "$2"
  exit "$?"
fi

run_main
