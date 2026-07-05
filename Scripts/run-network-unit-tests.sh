#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
DISCOVERY_TIMEOUT_SECONDS="${MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS:-45}"
TERMINATION_GRACE_SECONDS="${MAVIO_TEST_TERMINATION_GRACE_SECONDS:-15}"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.network-test-logs/unit/$(date +%Y%m%d-%H%M%S)-$$}"

phase_names=()
phase_statuses=()
phase_logs=()

mkdir -p "$LOG_DIR"

validate_positive_integer() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "error: %s must be a positive integer, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

validate_positive_integer "MAVIO_TEST_TIMEOUT_SECONDS" "$TEST_TIMEOUT_SECONDS"
validate_positive_integer "MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS" "$DISCOVERY_TIMEOUT_SECONDS"
validate_positive_integer "MAVIO_TEST_TERMINATION_GRACE_SECONDS" "$TERMINATION_GRACE_SECONDS"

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
  sleep "$TERMINATION_GRACE_SECONDS"
  kill -KILL -- "-$pid" 2>/dev/null || true
  kill -KILL "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift

  local pid start now status

  /usr/bin/perl -e 'setpgrp(0, 0) or die "setpgrp: $!\n"; exec @ARGV or die "exec @ARGV: $!\n";' "$@" &
  pid="$!"
  start="$(date +%s)"

  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      printf "Command timed out after %ss: %s\n" "$timeout_seconds" "$(quote_command "$@")" >&2
      terminate_timed_out_process "$pid"
      return 124
    fi

    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  set -e

  return "$status"
}

phase_log_name() {
  printf "%s" "$1" | tr -cs '[:alnum:]_.-' '_'
}

record_phase() {
  phase_names+=("$1")
  phase_statuses+=("$2")
  phase_logs+=("$3")
}

run_phase() {
  local name="$1"
  local function_name="$2"
  local log_file status

  log_file="$LOG_DIR/$(phase_log_name "$name").log"

  printf "\n==> %s\n" "$name"
  printf "Log: %s\n" "$log_file"

  set +e
  run_with_timeout "$TEST_TIMEOUT_SECONDS" "$BASH" "$0" __run_phase "$function_name" >"$log_file" 2>&1
  status="$?"
  set -e

  if [[ "$status" -eq 0 ]]; then
    printf "PASS %s\n" "$name"
    record_phase "$name" "PASS" "$log_file"
  else
    printf "FAIL %s (status %s)\n" "$name" "$status" >&2
    printf "Last log lines from %s:\n" "$log_file" >&2
    tail -n 80 "$log_file" >&2 || true
    record_phase "$name" "FAIL" "$log_file"
  fi

  return "$status"
}

skip_phase() {
  local name="$1"
  local reason="$2"
  local log_file

  log_file="$LOG_DIR/$(phase_log_name "$name").log"
  {
    printf "SKIP %s\n" "$name"
    printf "%s\n" "$reason"
  } >"$log_file"

  printf "\n==> %s\n" "$name"
  printf "SKIP %s (%s)\n" "$name" "$reason"
  printf "Log: %s\n" "$log_file"
  record_phase "$name" "SKIP" "$log_file"
}

print_summary() {
  local failed=0
  local index

  printf "\n== Network unit test summary ==\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Logs: %s\n" "$LOG_DIR"

  for index in "${!phase_names[@]}"; do
    printf "%-32s %-5s %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "${phase_logs[$index]}"
    if [[ "${phase_statuses[$index]}" == "FAIL" ]]; then
      failed=1
    fi
  done

  return "$failed"
}

find_ios_simulator_id() {
  local devices_json devices_file status

  devices_json="$(run_with_timeout "$DISCOVERY_TIMEOUT_SECONDS" xcrun simctl list -j devices available)" || return "$?"
  devices_file="$(mktemp)"
  printf "%s" "$devices_json" >"$devices_file"

  set +e
  run_with_timeout "$DISCOVERY_TIMEOUT_SECONDS" ruby -rjson -e '
    devices = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices", {})
    iphones = devices.values.flatten.select do |device|
      device["isAvailable"] != false && device["name"].to_s.include?("iPhone")
    end

    preferred = ENV["MAVIO_IOS_TEST_SIMULATOR_NAME"]
    selected =
      (preferred && iphones.find { |device| device["name"] == preferred }) ||
      iphones.find { |device| device["state"] == "Booted" } ||
      iphones.find { |device| device["name"] == "iPhone 16" } ||
      iphones.first

    puts selected["udid"] if selected
  ' "$devices_file"
  status="$?"
  set -e

  rm -f "$devices_file"
  return "$status"
}

ios_destination() {
  if [[ -n "${MAVIO_IOS_TEST_DESTINATION:-}" ]]; then
    printf "%s" "$MAVIO_IOS_TEST_DESTINATION"
    return 0
  fi

  local simulator_id
  simulator_id="$(find_ios_simulator_id)" || return "$?"
  if [[ -z "$simulator_id" ]]; then
    printf "error: no available iPhone simulator found. Set MAVIO_IOS_TEST_DESTINATION.\n" >&2
    return 1
  fi

  printf "id=%s" "$simulator_id"
}

find_jdk17_home() {
  local candidate

  if candidate="$(/usr/libexec/java_home -v 17 2>/dev/null)"; then
    printf "%s" "$candidate"
    return 0
  fi

  for candidate in \
    "/opt/homebrew/opt/openjdk@17" \
    "/usr/local/opt/openjdk@17"; do
    if [[ -x "$candidate/bin/java" ]]; then
      printf "%s" "$candidate"
      return 0
    fi
  done

  if command -v brew >/dev/null 2>&1; then
    candidate="$(brew --prefix openjdk@17 2>/dev/null || true)"
    if [[ -n "$candidate" && -x "$candidate/bin/java" ]]; then
      printf "%s" "$candidate"
      return 0
    fi
  fi

  if command -v java >/dev/null 2>&1; then
    local java_version
    java_version="$(java -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
    if [[ "$(java_major_version "$java_version")" -ge 17 ]]; then
      return 0
    fi
  fi

  return 1
}

java_major_version() {
  local version="$1"

  printf "%s" "$version" | sed -E 's/^1\.([0-9]+).*/\1/; s/^([0-9]+).*/\1/'
}

phase_ios_package_tests() {
  cd "$IOS_REPO"
  swift test --package-path Packages/MavioNetwork
}

phase_ios_backend_smoke_tool_tests() {
  cd "$IOS_REPO/Tools/MavioBackendSmoke"
  swift test
}

phase_ios_app_network_wiring_tests() {
  local destination

  cd "$IOS_REPO"
  destination="$(ios_destination)"
  printf "Destination: %s\n" "$destination"
  xcodebuild test \
    -project Mavio.xcodeproj \
    -scheme Mavio \
    -destination "$destination" \
    -only-testing:MavioTests/NetworkWiringTests \
    -only-testing:MavioTests/RealBackendConfigurationTests \
    -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO
}

phase_android_jvm_network_tests() {
  local java_home java_version

  if [[ ! -x "$ANDROID_REPO/gradlew" ]]; then
    printf "error: missing Android Gradle wrapper at %s/gradlew. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]]; then
    java_version="$("$JAVA_HOME/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
    if [[ "$(java_major_version "$java_version")" -lt 17 ]]; then
      printf "error: JAVA_HOME must point to JDK 17 or newer for Android Gradle tests, got version '%s' at %s.\n" "$java_version" "$JAVA_HOME" >&2
      return 1
    fi
  elif java_home="$(find_jdk17_home)"; then
    export JAVA_HOME="$java_home"
  else
    printf "error: missing compatible JDK. Install JDK 17 or newer, or export JAVA_HOME before running Android Gradle tests.\n" >&2
    return 1
  fi

  cd "$ANDROID_REPO"
  MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures" \
    MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    ./gradlew \
      --no-daemon \
      --dependency-verification strict \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-network:check :mavio-app-networking:check
}

run_main() {
  local status=0

  printf "Network unit gate\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Logs: %s\n" "$LOG_DIR"

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "error: refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    skip_phase "iOS package tests" "MAVIO_SKIP_IOS=1"
    skip_phase "iOS backend smoke tool tests" "MAVIO_SKIP_IOS=1"
    skip_phase "iOS app network wiring tests" "MAVIO_SKIP_IOS=1"
  else
    run_phase "iOS package tests" phase_ios_package_tests || status=1
    run_phase "iOS backend smoke tool tests" phase_ios_backend_smoke_tool_tests || status=1
    run_phase "iOS app network wiring tests" phase_ios_app_network_wiring_tests || status=1
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    skip_phase "Android JVM network tests" "MAVIO_SKIP_ANDROID=1"
  else
    run_phase "Android JVM network tests" phase_android_jvm_network_tests || status=1
  fi

  print_summary || status=1
  return "$status"
}

if [[ "${1:-}" == "__run_phase" ]]; then
  shift
  "$@"
else
  run_main
fi
