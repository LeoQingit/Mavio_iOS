#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
DISCOVERY_TIMEOUT_SECONDS="${MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS:-45}"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.network-test-logs/coverage/$(date +%Y%m%d-%H%M%S)-$$}"
ARTIFACT_DIR="$LOG_DIR/artifacts"
IOS_PACKAGE_ARTIFACT_DIR="$ARTIFACT_DIR/ios-package"
IOS_APP_RESULT_BUNDLE="$ARTIFACT_DIR/Mavio-Network.xcresult"
ANDROID_ARTIFACT_DIR="$ARTIFACT_DIR/android"

phase_names=()
phase_statuses=()
phase_logs=()

mkdir -p "$ARTIFACT_DIR"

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

  printf "\n== Network coverage summary ==\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Logs: %s\n" "$LOG_DIR"
  printf "Artifacts: %s\n" "$ARTIFACT_DIR"

  for index in "${!phase_names[@]}"; do
    printf "%-36s %-5s %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "${phase_logs[$index]}"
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

require_jdk17() {
  local java_home java_version

  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]]; then
    java_version="$("$JAVA_HOME/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
    if [[ "$java_version" == 17.* ]]; then
      return 0
    fi

    printf "error: JAVA_HOME must point to JDK 17 for Android Gradle tests, got version '%s' at %s.\n" "$java_version" "$JAVA_HOME" >&2
    return 1
  fi

  if java_home="$(find_jdk17_home)"; then
    export JAVA_HOME="$java_home"
    return 0
  fi

  printf "error: missing JDK 17. Install JDK 17 or export JAVA_HOME before running Android Gradle tests.\n" >&2
  return 1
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

  return 1
}

copy_if_exists() {
  local source="$1"
  local destination="$2"

  if [[ -e "$source" ]]; then
    mkdir -p "$(dirname "$destination")"
    cp -R "$source" "$destination"
  fi
}

phase_ios_package_coverage() {
  cd "$IOS_REPO"
  mkdir -p "$IOS_PACKAGE_ARTIFACT_DIR"
  swift test --package-path Packages/MavioNetwork --enable-code-coverage
  find Packages/MavioNetwork/.build -type f \( -name '*.profdata' -o -name '*.json' -o -name '*.txt' \) > "$IOS_PACKAGE_ARTIFACT_DIR/package-coverage-files.txt" || true
}

phase_ios_app_coverage() {
  local destination

  cd "$IOS_REPO"
  rm -rf "$IOS_APP_RESULT_BUNDLE"
  destination="$(ios_destination)"
  printf "Destination: %s\n" "$destination"
  xcodebuild test \
    -project Mavio.xcodeproj \
    -scheme Mavio \
    -destination "$destination" \
    -enableCodeCoverage YES \
    -resultBundlePath "$IOS_APP_RESULT_BUNDLE" \
    -only-testing:MavioTests/NetworkWiringTests \
    -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO

  if xcrun xccov view --report "$IOS_APP_RESULT_BUNDLE" > "$ARTIFACT_DIR/ios-xccov-report.txt" 2>"$ARTIFACT_DIR/ios-xccov-report.stderr"; then
    :
  else
    printf "warning: xccov report extraction failed; see %s\n" "$ARTIFACT_DIR/ios-xccov-report.stderr" >&2
  fi
}

phase_android_reports() {
  if [[ ! -x "$ANDROID_REPO/gradlew" ]]; then
    printf "error: missing Android Gradle wrapper at %s/gradlew. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  require_jdk17

  cd "$ANDROID_REPO"
  ./gradlew :mavio-network:test :mavio-app-networking:test

  mkdir -p "$ANDROID_ARTIFACT_DIR"
  copy_if_exists "$ANDROID_REPO/mavio-network/build/reports/tests/test" "$ANDROID_ARTIFACT_DIR/mavio-network-test-report"
  copy_if_exists "$ANDROID_REPO/mavio-network/build/test-results/test" "$ANDROID_ARTIFACT_DIR/mavio-network-test-results"
  copy_if_exists "$ANDROID_REPO/mavio-app-networking/build/reports/tests/test" "$ANDROID_ARTIFACT_DIR/mavio-app-networking-test-report"
  copy_if_exists "$ANDROID_REPO/mavio-app-networking/build/test-results/test" "$ANDROID_ARTIFACT_DIR/mavio-app-networking-test-results"
}

run_main() {
  local status=0

  printf "Network coverage artifact collector\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Logs: %s\n" "$LOG_DIR"
  printf "Artifacts: %s\n" "$ARTIFACT_DIR"

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    skip_phase "iOS package coverage" "MAVIO_SKIP_IOS=1"
    skip_phase "iOS app xccov coverage" "MAVIO_SKIP_IOS=1"
  else
    run_phase "iOS package coverage" phase_ios_package_coverage || status=1
    run_phase "iOS app xccov coverage" phase_ios_app_coverage || status=1
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    skip_phase "Android JVM reports" "MAVIO_SKIP_ANDROID=1"
  else
    run_phase "Android JVM reports" phase_android_reports || status=1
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
