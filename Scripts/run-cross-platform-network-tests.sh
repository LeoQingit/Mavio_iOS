#!/usr/bin/env bash
set -euo pipefail

DEFAULT_BASE_URL="http://testing.api.mavio.ai:9000"
BASE_URL="${MAVIO_TEST_BASE_URL:-$DEFAULT_BASE_URL}"
VERIFICATION_CODE="${MAVIO_TEST_VERIFICATION_CODE:-037941}"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
ANDROID_AVD_NAME="${MAVIO_ANDROID_AVD_NAME:-MavioNetworkApiTest}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
ANDROID_BOOT_TIMEOUT_SECONDS="${MAVIO_ANDROID_BOOT_TIMEOUT_SECONDS:-240}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
SCRIPT_PATH="$SCRIPT_DIR/run-cross-platform-network-tests.sh"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.real-backend-test-logs/$(date +%Y%m%d-%H%M%S)}"

if [[ -n "${ANDROID_HOME:-}" ]]; then
  ANDROID_HOME_RESOLVED="$ANDROID_HOME"
elif [[ -n "${ANDROID_SDK_ROOT:-}" ]]; then
  ANDROID_HOME_RESOLVED="$ANDROID_SDK_ROOT"
elif [[ -n "${MAVIO_ANDROID_HOME:-}" ]]; then
  ANDROID_HOME_RESOLVED="$MAVIO_ANDROID_HOME"
else
  ANDROID_HOME_RESOLVED="$HOME/Library/Android/sdk"
fi

ADB="$ANDROID_HOME_RESOLVED/platform-tools/adb"
EMULATOR="$ANDROID_HOME_RESOLVED/emulator/emulator"
EMULATOR_PID=""

mkdir -p "$LOG_DIR"
export ANDROID_HOME="$ANDROID_HOME_RESOLVED"
export PATH="$ANDROID_HOME_RESOLVED/platform-tools:$ANDROID_HOME_RESOLVED/emulator:$PATH"

phase_names=()
phase_statuses=()
phase_logs=()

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

record_phase() {
  phase_names+=("$1")
  phase_statuses+=("$2")
  phase_logs+=("$3")
}

phase_log_name() {
  printf "%s" "$1" | tr -cs '[:alnum:]_.-' '_'
}

run_phase() {
  local name="$1"
  local timeout_seconds="$2"
  shift 2

  local log_file status
  log_file="$LOG_DIR/$(phase_log_name "$name").log"

  printf "\n==> %s\n" "$name"
  printf "Log: %s\n" "$log_file"

  set +e
  run_with_timeout "$timeout_seconds" \
    env \
      MAVIO_TEST_LOG_DIR="$LOG_DIR" \
      "$BASH" "$SCRIPT_PATH" __run_phase_function "$@" >"$log_file" 2>&1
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

  printf "\n== Cross-platform real backend summary ==\n"
  printf "Base URL: %s\n" "$BASE_URL"
  printf "Logs: %s\n" "$LOG_DIR"

  for index in "${!phase_names[@]}"; do
    printf "%-32s %-5s %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "${phase_logs[$index]}"
    if [[ "${phase_statuses[$index]}" == "FAIL" ]]; then
      failed=1
    fi
  done

  if (( failed == 0 )); then
    return 0
  fi

  print_failure_attribution
  return 1
}

phase_status() {
  local name="$1"
  local index

  for index in "${!phase_names[@]}"; do
    if [[ "${phase_names[$index]}" == "$name" ]]; then
      printf "%s" "${phase_statuses[$index]}"
      return 0
    fi
  done

  printf "SKIP"
}

phase_log() {
  local name="$1"
  local index

  for index in "${!phase_names[@]}"; do
    if [[ "${phase_names[$index]}" == "$name" ]]; then
      printf "%s" "${phase_logs[$index]}"
      return 0
    fi
  done

  printf "-"
}

phase_command_label() {
  case "$1" in
    "preflight")
      printf "toolchain preflight"
      ;;
    "iOS CLI smoke")
      printf "swift build && Tools/MavioBackendSmoke/.build/debug/MavioBackendSmoke"
      ;;
    "Android JVM smoke")
      printf "./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest"
      ;;
    "iOS App XCTest")
      printf "Scripts/run-real-backend-tests.sh"
      ;;
    "Android instrumentation")
      printf "./gradlew :mavio-android-test-host:connectedDebugAndroidTest"
      ;;
    *)
      printf "%s" "$1"
      ;;
  esac
}

print_failed_phase_context() {
  local index name

  printf "Failed phase context:\n"
  for index in "${!phase_names[@]}"; do
    if [[ "${phase_statuses[$index]}" == "FAIL" ]]; then
      name="${phase_names[$index]}"
      printf "%s\n" "- $name: command='$(phase_command_label "$name")' log='${phase_logs[$index]}'"
    fi
  done
}

print_failure_attribution() {
  local preflight ios_cli android_jvm ios_xctest android_instrumentation

  preflight="$(phase_status "preflight")"
  ios_cli="$(phase_status "iOS CLI smoke")"
  android_jvm="$(phase_status "Android JVM smoke")"
  ios_xctest="$(phase_status "iOS App XCTest")"
  android_instrumentation="$(phase_status "Android instrumentation")"

  printf "\nFailure attribution:\n"
  if [[ "$preflight" == "FAIL" ]]; then
    printf "Local toolchain likely. Fix the preflight failure before interpreting backend or platform behavior. Log: %s\n" "$(phase_log "preflight")"
    print_failed_phase_context
    return
  fi

  if [[ "$ios_cli" == "FAIL" && "$android_jvm" == "FAIL" ]]; then
    printf "Backend contract or backend availability likely. Both fast control groups failed against %s.\n" "$BASE_URL"
  elif [[ "$ios_cli" == "FAIL" ]]; then
    printf "iOS platform implementation likely. Android JVM control group did not fail, but iOS CLI did.\n"
  elif [[ "$android_jvm" == "FAIL" ]]; then
    printf "Android platform implementation likely. iOS CLI control group did not fail, but Android JVM did.\n"
  elif [[ "$ios_cli" == "PASS" && "$ios_xctest" == "FAIL" ]]; then
    printf "iOS Simulator or app wiring likely. iOS CLI passed but App XCTest failed.\n"
  elif [[ "$android_jvm" == "PASS" && "$android_instrumentation" == "FAIL" ]]; then
    printf "Android Emulator, APK install, or app wiring likely. Android JVM smoke passed but instrumentation failed.\n"
  else
    printf "One or more requested phases failed. Use the failed phase context below.\n"
  fi

  print_failed_phase_context
}

cleanup_emulator() {
  if [[ -n "$EMULATOR_PID" ]]; then
    kill "$EMULATOR_PID" 2>/dev/null || true
  fi
}

trap cleanup_emulator EXIT

resolve_jdk17() {
  local java_home java_version

  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]]; then
    java_version="$("$JAVA_HOME/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')"
    if [[ "$java_version" == 17.* ]]; then
      printf "%s" "$JAVA_HOME"
      return 0
    fi
  fi

  if java_home="$(/usr/libexec/java_home -v 17 2>/dev/null)"; then
    printf "%s" "$java_home"
    return 0
  fi

  if command -v java >/dev/null 2>&1; then
    java_version="$(java -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')"
    if [[ "$java_version" == 17.* ]]; then
      return 0
    fi
  fi

  return 1
}

preflight() {
  printf "Base URL: %s\n" "$BASE_URL"
  printf "Verification code: %s\n" "$VERIFICATION_CODE"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Android SDK: %s\n" "$ANDROID_HOME_RESOLVED"
  printf "Android AVD: %s\n" "$ANDROID_AVD_NAME"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Android boot timeout: %ss\n" "$ANDROID_BOOT_TIMEOUT_SECONDS"
  printf "Logs: %s\n" "$LOG_DIR"

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    printf "iOS phases are skipped by MAVIO_SKIP_IOS=1; skipping xcrun/simctl checks.\n"
  else
    if ! command -v xcrun >/dev/null 2>&1; then
      printf "missing xcrun. Install Xcode Command Line Tools and select an Xcode with xcode-select.\n" >&2
      return 1
    fi

    if ! xcrun simctl help >/dev/null 2>&1; then
      printf "missing simctl. Ensure Xcode is installed and xcrun simctl is available.\n" >&2
      return 1
    fi
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "Android phases are skipped by MAVIO_SKIP_ANDROID=1; skipping Android toolchain checks.\n"
    return 0
  fi

  if [[ ! -x "$ANDROID_REPO/gradlew" ]]; then
    printf "missing Android Gradle wrapper at %s/gradlew. Set MAVIO_ANDROID_REPO to the Android repo path.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  if [[ ! -d "$ANDROID_HOME_RESOLVED" ]]; then
    printf "missing Android SDK at %s. Export ANDROID_HOME, ANDROID_SDK_ROOT, or MAVIO_ANDROID_HOME.\n" "$ANDROID_HOME_RESOLVED" >&2
    return 1
  fi

  if [[ ! -x "$ADB" ]]; then
    printf "missing adb at %s. Install Android SDK platform-tools or fix Android SDK env vars.\n" "$ADB" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1" ]]; then
    printf "Device phases are skipped by MAVIO_SKIP_DEVICE_TESTS=1; skipping Android emulator check.\n"
  elif [[ ! -x "$EMULATOR" ]]; then
    printf "missing emulator at %s. Install Android Emulator or fix Android SDK env vars.\n" "$EMULATOR" >&2
    return 1
  fi

  if ! resolve_jdk17 >/dev/null; then
    printf "missing JDK 17. Install JDK 17 or export JAVA_HOME before running Android Gradle tests.\n" >&2
    return 1
  fi
}

collect_android_diagnostics() {
  local prefix="$1"

  "$ADB" devices -l >"$LOG_DIR/${prefix}_adb_devices.log" 2>&1 || true
  "$ADB" logcat -d -t 300 >"$LOG_DIR/${prefix}_logcat.log" 2>&1 || true
}

wait_for_package_manager() {
  local start now
  start="$(date +%s)"

  while true; do
    if "$ADB" shell cmd package list packages >/dev/null 2>&1; then
      return 0
    fi

    now="$(date +%s)"
    if (( now - start >= ANDROID_BOOT_TIMEOUT_SECONDS )); then
      printf "Timed out waiting for Android package manager responsiveness after %ss.\n" "$ANDROID_BOOT_TIMEOUT_SECONDS" >&2
      collect_android_diagnostics "android_package_manager_timeout"
      return 124
    fi

    sleep 2
  done
}

wait_for_emulator_boot() {
  local start now boot_completed status
  start="$(date +%s)"

  set +e
  run_with_timeout "$ANDROID_BOOT_TIMEOUT_SECONDS" "$ADB" wait-for-device
  status="$?"
  set -e
  if [[ "$status" -ne 0 ]]; then
    printf "Timed out or failed waiting for Android emulator adb device (status %s).\n" "$status" >&2
    collect_android_diagnostics "android_wait_for_device_failure"
    return "$status"
  fi

  while true; do
    boot_completed="$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    if [[ "$boot_completed" == "1" ]]; then
      wait_for_package_manager
      return "$?"
    fi

    now="$(date +%s)"
    if (( now - start >= ANDROID_BOOT_TIMEOUT_SECONDS )); then
      printf "Timed out waiting for Android emulator boot_completed=1 after %ss.\n" "$ANDROID_BOOT_TIMEOUT_SECONDS" >&2
      collect_android_diagnostics "android_boot_timeout"
      return 124
    fi

    sleep 2
  done
}

ensure_android_device() {
  local booted status

  if [[ -n "${MAVIO_ANDROID_DEVICE_ID:-}" ]]; then
    printf "Using Android device from MAVIO_ANDROID_DEVICE_ID=%s\n" "$MAVIO_ANDROID_DEVICE_ID"
    set +e
    run_with_timeout "$ANDROID_BOOT_TIMEOUT_SECONDS" "$ADB" -s "$MAVIO_ANDROID_DEVICE_ID" wait-for-device
    status="$?"
    set -e
    if [[ "$status" -ne 0 ]]; then
      printf "Timed out or failed waiting for Android device %s (status %s).\n" "$MAVIO_ANDROID_DEVICE_ID" "$status" >&2
      collect_android_diagnostics "android_selected_device_failure"
      return "$status"
    fi
    export ANDROID_SERIAL="$MAVIO_ANDROID_DEVICE_ID"
    return 0
  fi

  booted="$("$ADB" devices | awk 'NR > 1 && $2 == "device" { print $1; exit }')"
  if [[ -n "$booted" ]]; then
    printf "Using booted Android device %s\n" "$booted"
    export ANDROID_SERIAL="$booted"
    return 0
  fi

  if ! "$EMULATOR" -list-avds | grep -qx "$ANDROID_AVD_NAME"; then
    "$ADB" devices -l >"$LOG_DIR/android_devices_no_booted_device.log" 2>&1 || true
    printf "No booted Android device found and AVD '%s' does not exist.\n" "$ANDROID_AVD_NAME" >&2
    printf "Start a device, create that AVD, set MAVIO_ANDROID_AVD_NAME, or set MAVIO_ANDROID_DEVICE_ID.\n" >&2
    return 1
  fi

  printf "Starting Android AVD %s\n" "$ANDROID_AVD_NAME"
  "$EMULATOR" -avd "$ANDROID_AVD_NAME" -no-snapshot-save -no-boot-anim >"$LOG_DIR/android_emulator.log" 2>&1 &
  EMULATOR_PID="$!"

  wait_for_emulator_boot
}

ios_cli_smoke() {
  cd "$IOS_REPO/Tools/MavioBackendSmoke"
  run_with_timeout "$TEST_TIMEOUT_SECONDS" swift build
  run_with_timeout "$TEST_TIMEOUT_SECONDS" \
    env \
      MAVIO_RUN_REAL_BACKEND_TESTS=1 \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
      .build/debug/MavioBackendSmoke
}

android_jvm_smoke() {
  cd "$ANDROID_REPO"
  run_with_timeout "$TEST_TIMEOUT_SECONDS" \
    env \
      MAVIO_RUN_REAL_BACKEND_TESTS=1 \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
      ./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
}

ios_app_xctest() {
  cd "$IOS_REPO"
  run_with_timeout "$TEST_TIMEOUT_SECONDS" \
    env \
      MAVIO_RUN_REAL_BACKEND_TESTS=1 \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
      MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL" \
      MAVIO_REAL_BACKEND_TEST_TIMEOUT="$TEST_TIMEOUT_SECONDS" \
      Scripts/run-real-backend-tests.sh
}

android_instrumentation() {
  ensure_android_device
  "$ADB" devices -l >"$LOG_DIR/android_devices_before_instrumentation.log" 2>&1 || true

  set +e
  cd "$ANDROID_REPO"
  run_with_timeout "$TEST_TIMEOUT_SECONDS" \
    env \
      MAVIO_RUN_REAL_BACKEND_TESTS=1 \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
      ./gradlew :mavio-android-test-host:connectedDebugAndroidTest
  local status="$?"
  set -e

  if [[ "$status" -ne 0 ]]; then
    collect_android_diagnostics "android_instrumentation_failure"
  fi

  return "$status"
}

if [[ "${1:-}" == "__run_phase_function" ]]; then
  shift
  "$@"
  exit "$?"
fi

final_status=0

run_phase "preflight" 120 preflight || {
  print_summary || true
  exit 1
}

if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
  skip_phase "iOS CLI smoke" "MAVIO_SKIP_IOS=1"
else
  run_phase "iOS CLI smoke" "$TEST_TIMEOUT_SECONDS" ios_cli_smoke || final_status=1
fi

if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
  skip_phase "Android JVM smoke" "MAVIO_SKIP_ANDROID=1"
else
  run_phase "Android JVM smoke" "$TEST_TIMEOUT_SECONDS" android_jvm_smoke || final_status=1
fi

if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1" ]]; then
  skip_phase "iOS App XCTest" "MAVIO_SKIP_DEVICE_TESTS=1"
elif [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
  skip_phase "iOS App XCTest" "MAVIO_SKIP_IOS=1"
else
  run_phase "iOS App XCTest" "$TEST_TIMEOUT_SECONDS" ios_app_xctest || final_status=1
fi

if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1" ]]; then
  skip_phase "Android instrumentation" "MAVIO_SKIP_DEVICE_TESTS=1"
elif [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
  skip_phase "Android instrumentation" "MAVIO_SKIP_ANDROID=1"
else
  run_phase "Android instrumentation" "$TEST_TIMEOUT_SECONDS" android_instrumentation || final_status=1
fi

print_summary || final_status=1
exit "$final_status"
