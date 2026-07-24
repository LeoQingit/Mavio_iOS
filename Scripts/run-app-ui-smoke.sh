#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
VERIFIER="$SCRIPT_DIR/verify-app-ui-smoke-evidence.rb"
TEST_TIMEOUT_SECONDS="${MAVIO_APP_UI_SMOKE_TEST_TIMEOUT_SECONDS:-720}"
TERMINATION_GRACE_SECONDS="${MAVIO_APP_UI_SMOKE_TERMINATION_GRACE_SECONDS:-5}"
ACTIVE_PROCESS_GROUP_PID=""
SIMULATOR_ID=""
SIMULATOR_CREATED=0
OUTPUT_CREATED=0
CLASSIFICATION="runner-failed"

usage() {
  printf "Usage: %s --output-dir PATH\n" "$0" >&2
}

validate_positive_integer() {
  local name="$1"
  local value="$2"
  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "error: %s must be a positive integer, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

quote_command() {
  local quoted=()
  local argument
  for argument in "$@"; do
    printf -v argument "%q" "$argument"
    quoted+=("$argument")
  done
  printf "%s" "${quoted[*]}"
}

terminate_process_group() {
  local pid="$1"
  if ! kill -TERM -- "-$pid" 2>/dev/null; then
    kill -TERM "$pid" 2>/dev/null || true
  fi
  sleep "$TERMINATION_GRACE_SECONDS"
  if ! kill -KILL -- "-$pid" 2>/dev/null; then
    kill -KILL "$pid" 2>/dev/null || true
  fi
  wait "$pid" 2>/dev/null || true
  [[ "$ACTIVE_PROCESS_GROUP_PID" != "$pid" ]] || ACTIVE_PROCESS_GROUP_PID=""
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift
  local pid start now status restore_errexit=0

  /usr/bin/perl -e 'setpgrp(0, 0) or die "setpgrp: $!\n"; exec @ARGV or die "exec @ARGV: $!\n";' "$@" &
  pid="$!"
  ACTIVE_PROCESS_GROUP_PID="$pid"
  start="$(date +%s)"
  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if ((now - start >= timeout_seconds)); then
      printf "error: command timed out after %ss: %s\n" \
        "$timeout_seconds" "$(quote_command "$@")" >&2
      terminate_process_group "$pid"
      return 124
    fi
    sleep 1
  done

  [[ "$-" == *e* ]] && restore_errexit=1
  set +e
  wait "$pid"
  status="$?"
  ACTIVE_PROCESS_GROUP_PID=""
  [[ "$restore_errexit" -eq 0 ]] || set -e
  return "$status"
}

handle_signal() {
  local status="$1"
  trap '' INT TERM
  if [[ -n "$ACTIVE_PROCESS_GROUP_PID" ]]; then
    terminate_process_group "$ACTIVE_PROCESS_GROUP_PID"
  fi
  exit "$status"
}

write_gate_summary() {
  local status="$1"
  ruby -rjson -e '
    output, status, classification, test_summary = ARGV
    summary = {
      "schemaVersion" => 1,
      "status" => status == "0" ? "PASS" : "FAIL",
      "classification" => classification,
    }
    if File.file?(test_summary)
      test = JSON.parse(File.read(test_summary))
      %w[discovered executed passed skipped failed unknown].each do |key|
        summary[key] = test.fetch(key)
      end
    end
    File.write(output, JSON.pretty_generate(summary) + "\n")
  ' "$OUTPUT_DIR/gate-summary.json" "$status" "$CLASSIFICATION" "$OUTPUT_DIR/test/summary.json"
}

finish() {
  local status="$?"
  local cleanup_status=0
  trap - EXIT INT TERM

  if [[ "$SIMULATOR_CREATED" -eq 1 && -n "$SIMULATOR_ID" ]]; then
    xcrun simctl shutdown "$SIMULATOR_ID" >/dev/null 2>&1 || true
    xcrun simctl delete "$SIMULATOR_ID" >/dev/null 2>&1 || cleanup_status=1
  fi
  if [[ "$cleanup_status" -ne 0 && "$status" -eq 0 ]]; then
    status=1
    CLASSIFICATION="simulator-cleanup-failed"
  fi
  if [[ "$OUTPUT_CREATED" -eq 1 ]]; then
    printf "%s\n" "$CLASSIFICATION" >"$OUTPUT_DIR/classification.txt"
    write_gate_summary "$status" || status=1
  fi
  exit "$status"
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
SIMCTL_CHILD_MAVIO_RUN_REAL_BACKEND_TESTS
SIMCTL_CHILD_MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS
SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL
SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE
SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE
SIMCTL_CHILD_MAVIO_TEST_BASE_URL
SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE
SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE
EOF
}

run_clean_with_timeout() {
  local timeout_seconds="$1"
  shift
  local clean_environment=(env)
  local name
  while IFS= read -r name; do
    case "$name" in
      MAVIO_*|SIMCTL_CHILD_MAVIO_*) clean_environment+=(-u "$name") ;;
    esac
  done < <(compgen -e)
  while IFS= read -r name; do
    [[ -n "$name" ]] && clean_environment+=(-u "$name")
  done < <(real_backend_environment_names)
  run_with_timeout "$timeout_seconds" "${clean_environment[@]}" "$@"
}

phase_remaining_seconds() {
  local elapsed
  elapsed="$(($(date +%s) - TEST_PHASE_STARTED_AT))"
  if ((elapsed >= TEST_TIMEOUT_SECONDS)); then
    printf "error: App UI smoke phase exceeded %ss\n" "$TEST_TIMEOUT_SECONDS" >&2
    return 124
  fi
  printf "%s" "$((TEST_TIMEOUT_SECONDS - elapsed))"
}

run_phase_command() {
  local remaining
  remaining="$(phase_remaining_seconds)" || return "$?"
  run_with_timeout "$remaining" "$@"
}

run_clean_phase_command() {
  local remaining
  remaining="$(phase_remaining_seconds)" || return "$?"
  run_clean_with_timeout "$remaining" "$@"
}

select_simulator_prototype() {
  ruby -rjson -e '
    devices = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices")
    candidates = devices.flat_map do |runtime, entries|
      next [] unless runtime.include?("SimRuntime.iOS-")
      entries.each_with_object([]) do |device, matches|
        next if device["isAvailable"] == false
        next unless device["name"].to_s.include?("iPhone")
        device_type = device["deviceTypeIdentifier"].to_s
        next if device_type.empty?
        matches << [device["name"].to_s, device_type, runtime]
      end
    end
    selected =
      candidates.reverse.find { |name, _device_type, _runtime| name == "iPhone 17" } ||
      candidates.reverse.find { |name, _device_type, _runtime| name.start_with?("iPhone 17") } ||
      candidates.last
    abort "error: no available iPhone simulator prototype found" unless selected
    puts [selected[1], selected[2]].join("\t")
  ' "$OUTPUT_DIR/environment/simctl-devices.json"
}

prepare_simulator_environment() {
  local name
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    xcrun simctl spawn "$SIMULATOR_ID" launchctl unsetenv "$name"
  done < <(real_backend_environment_names)
}

main() {
  local device_type runtime simulator_name
  local xcode_status verifier_status

  validate_positive_integer MAVIO_APP_UI_SMOKE_TEST_TIMEOUT_SECONDS "$TEST_TIMEOUT_SECONDS"
  validate_positive_integer MAVIO_APP_UI_SMOKE_TERMINATION_GRACE_SECONDS "$TERMINATION_GRACE_SECONDS"
  [[ -f "$VERIFIER" ]] || {
    printf "error: missing evidence verifier: %s\n" "$VERIFIER" >&2
    return 1
  }

  CLASSIFICATION="environment-capture-failed"
  xcodebuild -version >"$OUTPUT_DIR/environment/xcode-version.txt"

  CLASSIFICATION="simulator-discovery-failed"
  run_with_timeout 60 xcrun simctl list -j devices available \
    >"$OUTPUT_DIR/environment/simctl-devices.json"
  IFS=$'\t' read -r device_type runtime < <(select_simulator_prototype)
  [[ -n "$device_type" && -n "$runtime" ]] || {
    printf "error: simulator prototype selection returned no device/runtime\n" >&2
    return 1
  }

  CLASSIFICATION="simulator-create-failed"
  simulator_name="Mavio UI Smoke $$"
  SIMULATOR_ID="$(run_with_timeout 60 xcrun simctl create "$simulator_name" "$device_type" "$runtime")"
  [[ -n "$SIMULATOR_ID" ]] || {
    printf "error: simctl create returned no simulator identifier\n" >&2
    return 1
  }
  SIMULATOR_CREATED=1
  ruby -rjson -e '
    output, name, identifier, device_type, runtime = ARGV
    File.write(
      output,
      JSON.pretty_generate({
        "name" => name,
        "identifier" => identifier,
        "deviceTypeIdentifier" => device_type,
        "runtimeIdentifier" => runtime,
      }) + "\n"
    )
  ' "$OUTPUT_DIR/environment/simulator.json" "$simulator_name" "$SIMULATOR_ID" "$device_type" "$runtime"

  CLASSIFICATION="simulator-boot-failed"
  run_with_timeout 180 xcrun simctl boot "$SIMULATOR_ID"
  run_with_timeout 180 xcrun simctl bootstatus "$SIMULATOR_ID" -b
  prepare_simulator_environment

  TEST_PHASE_STARTED_AT="$(date +%s)"
  CLASSIFICATION="test-discovery-failed"
  run_clean_phase_command \
    xcodebuild test \
      -project "$IOS_REPO/Mavio.xcodeproj" \
      -scheme Mavio \
      -destination "id=$SIMULATOR_ID" \
      -only-testing:MavioInteractionUITests \
      -parallel-testing-enabled NO \
      -enumerate-tests \
      -test-enumeration-style flat \
      -test-enumeration-format json \
      -test-enumeration-output-path "$OUTPUT_DIR/test/discovery.json" \
      >"$OUTPUT_DIR/test/discovery.log" 2>&1

  CLASSIFICATION="test-execution-failed"
  set +e
  run_clean_phase_command \
    xcodebuild test \
      -project "$IOS_REPO/Mavio.xcodeproj" \
      -scheme Mavio \
      -destination "id=$SIMULATOR_ID" \
      -only-testing:MavioInteractionUITests \
      -parallel-testing-enabled NO \
      -resultBundlePath "$OUTPUT_DIR/test/MavioInteractionUITests.xcresult" \
      >"$OUTPUT_DIR/test/xcodebuild.log" 2>&1
  xcode_status="$?"
  set -e

  if [[ "$xcode_status" -eq 124 ]]; then
    CLASSIFICATION="test-execution-failed"
    return "$xcode_status"
  fi

  CLASSIFICATION="result-extraction-failed"
  run_phase_command \
    xcrun xcresulttool get test-results tests \
      --path "$OUTPUT_DIR/test/MavioInteractionUITests.xcresult" \
      --compact \
      >"$OUTPUT_DIR/test/results.json" \
      2>"$OUTPUT_DIR/test/results-export.log"

  CLASSIFICATION="attachment-export-failed"
  run_phase_command \
    xcrun xcresulttool export attachments \
      --path "$OUTPUT_DIR/test/MavioInteractionUITests.xcresult" \
      --output-path "$OUTPUT_DIR/test/attachments" \
      >"$OUTPUT_DIR/test/attachments-export.log" 2>&1

  CLASSIFICATION="evidence-verification-failed"
  set +e
  run_phase_command \
    ruby "$VERIFIER" \
      --discovery "$OUTPUT_DIR/test/discovery.json" \
      --results "$OUTPUT_DIR/test/results.json" \
      --output "$OUTPUT_DIR/test/summary.json" \
      >"$OUTPUT_DIR/test/verification.log" 2>&1
  verifier_status="$?"
  set -e

  if [[ "$xcode_status" -ne 0 ]]; then
    CLASSIFICATION="test-execution-failed"
    return "$xcode_status"
  fi
  if [[ "$verifier_status" -ne 0 ]]; then
    CLASSIFICATION="evidence-verification-failed"
    return "$verifier_status"
  fi

  CLASSIFICATION="passed"
}

if [[ "$#" -ne 2 || "$1" != "--output-dir" || -z "$2" ]]; then
  usage
  exit 2
fi
OUTPUT_DIR="$2"
if [[ -e "$OUTPUT_DIR" ]]; then
  printf "error: output directory already exists: %s\n" "$OUTPUT_DIR" >&2
  exit 2
fi
mkdir -p "$(dirname "$OUTPUT_DIR")"
mkdir "$OUTPUT_DIR"
OUTPUT_CREATED=1
mkdir "$OUTPUT_DIR/environment" "$OUTPUT_DIR/test"
exec > >(tee "$OUTPUT_DIR/runner.log") 2>&1

trap finish EXIT
trap 'handle_signal 130' INT
trap 'handle_signal 143' TERM

main
