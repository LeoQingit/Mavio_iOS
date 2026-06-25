#!/usr/bin/env bash
set -euo pipefail

SCHEME="Mavio"
DEFAULT_BASE_URL="http://testing.api.mavio.ai:9000"
SIMULATOR_NAME="${MAVIO_REAL_BACKEND_SIM_NAME:-Mavio Real Backend iPhone}"
DISCOVERY_TIMEOUT="${MAVIO_REAL_BACKEND_DISCOVERY_TIMEOUT:-45}"
BOOT_TIMEOUT="${MAVIO_REAL_BACKEND_BOOT_TIMEOUT:-180}"
TEST_TIMEOUT="${MAVIO_REAL_BACKEND_TEST_TIMEOUT:-1200}"
export SIMULATOR_NAME

if [[ -n "${MAVIO_REAL_BACKEND_BASE_URL:-}" ]]; then
  BASE_URL="$MAVIO_REAL_BACKEND_BASE_URL"
elif [[ -n "${MAVIO_TEST_BASE_URL:-}" ]]; then
  BASE_URL="$MAVIO_TEST_BASE_URL"
else
  BASE_URL="$DEFAULT_BASE_URL"
fi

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

  kill -TERM -- "-$pid" 2>/dev/null || true
  kill -TERM "$pid" 2>/dev/null || true
  sleep 2
  kill -KILL -- "-$pid" 2>/dev/null || true
  kill -KILL "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift

  local stdout_file stderr_file pid start now status
  stdout_file="$(mktemp)"
  stderr_file="$(mktemp)"

  /usr/bin/perl -e 'setpgrp(0, 0) or die "setpgrp: $!\n"; exec @ARGV or die "exec @ARGV: $!\n";' "$@" >"$stdout_file" 2>"$stderr_file" &
  pid="$!"
  start="$(date +%s)"

  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      printf "Command timed out after %ss: %s\n" "$timeout_seconds" "$(quote_command "$@")" >&2

      terminate_timed_out_process "$pid"

      if [[ -s "$stdout_file" ]]; then
        printf "\n--- stdout ---\n" >&2
        cat "$stdout_file" >&2
      fi

      if [[ -s "$stderr_file" ]]; then
        printf "\n--- stderr ---\n" >&2
        cat "$stderr_file" >&2
      fi

      rm -f "$stdout_file" "$stderr_file"
      return 124
    fi

    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  set -e

  if [[ -s "$stdout_file" ]]; then
    cat "$stdout_file"
  fi

  if [[ -s "$stderr_file" ]]; then
    cat "$stderr_file" >&2
  fi

  rm -f "$stdout_file" "$stderr_file"
  return "$status"
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo_root="$script_dir"

while [[ "$repo_root" != "/" && ! -d "$repo_root/Mavio.xcodeproj" ]]; do
  repo_root="$(dirname "$repo_root")"
done

if [[ ! -d "$repo_root/Mavio.xcodeproj" ]]; then
  printf "error: could not locate Mavio.xcodeproj from %s\n" "$script_dir" >&2
  exit 1
fi

PROJECT="$repo_root/Mavio.xcodeproj"

find_existing_simulator() {
  local devices_json devices_file status
  devices_json="$(run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl list -j devices available)" || return "$?"
  devices_file="$(mktemp)"
  printf "%s" "$devices_json" >"$devices_file"

  set +e
  run_with_timeout "$DISCOVERY_TIMEOUT" ruby -rjson -e '
    devices = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices", {})
    iphones = devices.values.flatten.select do |device|
      device["isAvailable"] != false && device["name"].to_s.include?("iPhone")
    end

    preferred_name = ENV.fetch("SIMULATOR_NAME")
    selected =
      iphones.find { |device| device["name"] == preferred_name } ||
      iphones.find { |device| device["state"] == "Booted" } ||
      iphones.first

    puts selected["udid"] if selected
  ' "$devices_file"
  status="$?"
  set -e
  rm -f "$devices_file"
  return "$status"
}

latest_ios_runtime_identifier() {
  local runtimes_json runtimes_file status
  runtimes_json="$(run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl list -j runtimes)" || return "$?"
  runtimes_file="$(mktemp)"
  printf "%s" "$runtimes_json" >"$runtimes_file"

  set +e
  run_with_timeout "$DISCOVERY_TIMEOUT" ruby -rjson -e '
    runtimes = JSON.parse(File.read(ARGV.fetch(0))).fetch("runtimes", [])
    ios_runtimes = runtimes.select do |runtime|
      platform = runtime["platform"]
      runtime["isAvailable"] != false &&
        (platform.nil? || platform == "iOS") &&
        runtime["identifier"].to_s.include?("iOS")
    end

    selected = ios_runtimes.max_by do |runtime|
      runtime["version"].to_s.split(".").map { |part| part.to_i }
    end

    abort "error: no available iOS simulator runtime found" unless selected
    puts selected.fetch("identifier")
  ' "$runtimes_file"
  status="$?"
  set -e
  rm -f "$runtimes_file"
  return "$status"
}

iphone_device_type_identifier() {
  local device_types_json device_types_file status
  device_types_json="$(run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl list -j devicetypes)" || return "$?"
  device_types_file="$(mktemp)"
  printf "%s" "$device_types_json" >"$device_types_file"

  set +e
  run_with_timeout "$DISCOVERY_TIMEOUT" ruby -rjson -e '
    device_types = JSON.parse(File.read(ARGV.fetch(0))).fetch("devicetypes", [])
    iphones = device_types.select { |device_type| device_type["name"].to_s.include?("iPhone") }
    selected =
      iphones.find { |device_type| device_type["name"] == "iPhone 16" } ||
      iphones.first

    abort "error: no iPhone simulator device type found" unless selected
    puts selected.fetch("identifier")
  ' "$device_types_file"
  status="$?"
  set -e
  rm -f "$device_types_file"
  return "$status"
}

create_simulator() {
  local runtime_identifier device_type_identifier
  runtime_identifier="$(latest_ios_runtime_identifier)" || return "$?"
  device_type_identifier="$(iphone_device_type_identifier)" || return "$?"

  printf "Creating simulator '%s' with runtime %s and device type %s\n" \
    "$SIMULATOR_NAME" "$runtime_identifier" "$device_type_identifier" >&2
  run_with_timeout "$DISCOVERY_TIMEOUT" \
    xcrun simctl create "$SIMULATOR_NAME" "$device_type_identifier" "$runtime_identifier"
}

boot_simulator() {
  local boot_output boot_status

  set +e
  boot_output="$(run_with_timeout "$BOOT_TIMEOUT" xcrun simctl boot "$simulator_id" 2>&1)"
  boot_status="$?"
  set -e

  if [[ "$boot_status" -eq 0 ]]; then
    if [[ -n "$boot_output" ]]; then
      printf "%s\n" "$boot_output"
    fi

    return 0
  fi

  if [[ "$boot_status" -eq 124 ]]; then
    printf "Timed out booting simulator (exit 124)\n" >&2
    if [[ -n "$boot_output" ]]; then
      printf "%s\n" "$boot_output" >&2
    fi

    return 124
  fi

  if [[ "$boot_output" == *"already booted"* ||
        "$boot_output" == *"Already Booted"* ||
        "$boot_output" == *"Unable to boot device in current state: Booted"* ||
        "$boot_output" == *"current state: Booted"* ]]; then
    printf "Simulator is already booted; continuing\n"
    if [[ -n "$boot_output" ]]; then
      printf "%s\n" "$boot_output" >&2
    fi

    return 0
  fi

  printf "Failed to boot simulator (exit %s)\n" "$boot_status" >&2
  if [[ -n "$boot_output" ]]; then
    printf "%s\n" "$boot_output" >&2
  fi

  return "$boot_status"
}

if [[ -n "${MAVIO_REAL_BACKEND_SIM_ID:-}" ]]; then
  simulator_id="$MAVIO_REAL_BACKEND_SIM_ID"
  printf "Using simulator from MAVIO_REAL_BACKEND_SIM_ID\n"
elif [[ -n "${SIM_ID:-}" ]]; then
  simulator_id="$SIM_ID"
  printf "Using simulator from SIM_ID\n"
else
  printf "Discovering available iPhone simulator\n"
  if simulator_id="$(find_existing_simulator)"; then
    :
  else
    exit "$?"
  fi

  if [[ -z "$simulator_id" ]]; then
    printf "No available iPhone simulator found; creating one\n"
    if simulator_id="$(create_simulator)"; then
      :
    else
      exit "$?"
    fi
  fi
fi

printf "Base URL: %s\n" "$BASE_URL"
printf "Simulator ID: %s\n" "$simulator_id"
printf "Project: %s\n" "$PROJECT"
printf "Scheme: %s\n" "$SCHEME"

printf "Booting simulator\n"
boot_simulator

printf "Waiting for simulator bootstatus\n"
run_with_timeout "$BOOT_TIMEOUT" xcrun simctl bootstatus "$simulator_id" -b

printf "Configuring simulator test environment\n"
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_RUN_REAL_BACKEND_TESTS 1
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_REAL_BACKEND_BASE_URL "$BASE_URL"

printf "Running real backend XCTest\n"
cd "$repo_root"
export MAVIO_RUN_REAL_BACKEND_TESTS=1
export MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL"
export SIMCTL_CHILD_MAVIO_RUN_REAL_BACKEND_TESTS=1
export SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL"

run_with_timeout "$TEST_TIMEOUT" \
  xcodebuild test \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -destination "id=$simulator_id" \
    -only-testing:"MavioTests/RealBackendLifecycleTests" \
    -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO
