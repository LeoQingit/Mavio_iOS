#!/usr/bin/env bash
set -euo pipefail

SCHEME="Mavio"
DEFAULT_BASE_URL="https://testing.api.volosophy.ai"
MAX_VERIFICATION_CODE_FILE_BYTES=64
SIMULATOR_NAME="${MAVIO_REAL_BACKEND_SIM_NAME:-Mavio Real Backend iPhone}"
DISCOVERY_TIMEOUT="${MAVIO_REAL_BACKEND_DISCOVERY_TIMEOUT:-45}"
BOOT_TIMEOUT="${MAVIO_REAL_BACKEND_BOOT_TIMEOUT:-180}"
TEST_TIMEOUT="${MAVIO_REAL_BACKEND_TEST_TIMEOUT:-1200}"
TERMINATION_GRACE_SECONDS="${MAVIO_REAL_BACKEND_TERMINATION_GRACE_SECONDS:-15}"
export SIMULATOR_NAME

validate_positive_integer() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "error: %s must be a positive integer, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

resolve_base_url() {
  if [[ -n "${MAVIO_TEST_BASE_URL:-}" ]]; then
    printf "%s" "$MAVIO_TEST_BASE_URL"
  elif [[ -n "${MAVIO_REAL_BACKEND_BASE_URL:-}" ]]; then
    printf "%s" "$MAVIO_REAL_BACKEND_BASE_URL"
  elif [[ "${MAVIO_RELEASE_GATE:-}" == "1" ]]; then
    printf "MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL.\n" >&2
    return 1
  else
    printf "%s" "$DEFAULT_BASE_URL"
  fi
}

validate_base_url() {
  local base_url="$1"
  local scheme="${base_url%%:*}"
  scheme="$(printf "%s" "$scheme" | tr '[:upper:]' '[:lower:]')"

  if [[ "$scheme" == "http" && "${MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND:-}" != "1" ]]; then
    printf "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1.\n" >&2
    return 1
  fi
}

resolve_verification_code() {
  local code
  if [[ -n "${MAVIO_TEST_VERIFICATION_CODE_FILE:-}" ]]; then
    code="$(read_verification_code_file "$MAVIO_TEST_VERIFICATION_CODE_FILE")"
    printf "%s" "$code"
    return 0
  fi

  if [[ -n "${MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE:-}" ]]; then
    code="$(read_verification_code_file "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE")"
    printf "%s" "$code"
    return 0
  fi

  if [[ -n "${MAVIO_TEST_VERIFICATION_CODE:-}" ]]; then
    printf "%s" "$MAVIO_TEST_VERIFICATION_CODE"
  elif [[ -n "${MAVIO_REAL_BACKEND_VERIFICATION_CODE:-}" ]]; then
    printf "%s" "$MAVIO_REAL_BACKEND_VERIFICATION_CODE"
  elif [[ "${MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE:-}" == "1" ]]; then
    if [[ "${MAVIO_RELEASE_GATE:-}" == "1" ]]; then
      printf "MAVIO_RELEASE_GATE=1 requires an explicit verification code.\n" >&2
      return 1
    fi
    printf "037941"
  else
    printf "missing verification code. Set MAVIO_TEST_VERIFICATION_CODE or MAVIO_REAL_BACKEND_VERIFICATION_CODE; set MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 only for local manual fallback.\n" >&2
    return 1
  fi
}

read_verification_code_file() {
  local path="$1"
  local byte_count carriage_return_count newline_count last_byte code

  if [[ ! -f "$path" ]]; then
    printf "verification code file must be a regular file. pathPresent=true\n" >&2
    return 1
  fi

  byte_count="$(wc -c <"$path" | tr -d '[:space:]')"
  if [[ ! "$byte_count" =~ ^[0-9]+$ || "$byte_count" -gt "$MAX_VERIFICATION_CODE_FILE_BYTES" ]]; then
    printf "verification code file must be at most %s bytes. pathPresent=true\n" "$MAX_VERIFICATION_CODE_FILE_BYTES" >&2
    return 1
  fi

  carriage_return_count="$(tr -cd '\r' <"$path" | wc -c | tr -d '[:space:]')"
  if [[ "$carriage_return_count" -gt 0 ]]; then
    printf "verification code file must contain a single LF-terminated line without carriage returns. pathPresent=true\n" >&2
    return 1
  fi

  newline_count="$(tr -cd '\n' <"$path" | wc -c | tr -d '[:space:]')"
  if [[ "$newline_count" -gt 1 ]]; then
    printf "verification code file must contain a single LF-terminated line without carriage returns. pathPresent=true\n" >&2
    return 1
  fi
  if [[ "$newline_count" -eq 1 ]]; then
    last_byte="$(tail -c 1 "$path" | od -An -t x1 | tr -d '[:space:]')"
    if [[ "$last_byte" != "0a" ]]; then
      printf "verification code file must contain a single LF-terminated line without carriage returns. pathPresent=true\n" >&2
      return 1
    fi
  fi

  IFS= read -r code <"$path" || true
  if [[ -z "$code" ]]; then
    printf "verification code file is empty. pathPresent=true\n" >&2
    return 1
  fi

  printf "%s" "$code"
}

validate_positive_integer "MAVIO_REAL_BACKEND_DISCOVERY_TIMEOUT" "$DISCOVERY_TIMEOUT"
validate_positive_integer "MAVIO_REAL_BACKEND_BOOT_TIMEOUT" "$BOOT_TIMEOUT"
validate_positive_integer "MAVIO_REAL_BACKEND_TEST_TIMEOUT" "$TEST_TIMEOUT"
validate_positive_integer "MAVIO_REAL_BACKEND_TERMINATION_GRACE_SECONDS" "$TERMINATION_GRACE_SECONDS"

BASE_URL="$(resolve_base_url)"
validate_base_url "$BASE_URL"
VERIFICATION_CODE="$(resolve_verification_code)"
SIMULATOR_ENV_CONFIGURED=0
SIMULATOR_VERIFICATION_CODE_FILE=""
SIMULATOR_CREATED_BY_RUNNER=0
VERIFICATION_CODE_FILE="$(mktemp)"
timeout_temp_files=("$VERIFICATION_CODE_FILE")

cleanup_timeout_temp_files() {
  local file removed keep
  local remaining=()

  if [[ "$#" -eq 0 ]]; then
    if ((${#timeout_temp_files[@]})); then
      rm -f "${timeout_temp_files[@]}" 2>/dev/null || true
    fi
    timeout_temp_files=()
    return
  fi

  rm -f "$@" 2>/dev/null || true
  for file in "${timeout_temp_files[@]}"; do
    keep=1
    for removed in "$@"; do
      if [[ "$file" == "$removed" ]]; then
        keep=0
        break
      fi
    done
    if [[ "$keep" -eq 1 ]]; then
      remaining+=("$file")
    fi
  done
  if ((${#remaining[@]})); then
    timeout_temp_files=("${remaining[@]}")
  else
    timeout_temp_files=()
  fi
}

cleanup_simulator_environment() {
  cleanup_timeout_temp_files

  if [[ "$SIMULATOR_ENV_CONFIGURED" -eq 1 && -n "${simulator_id:-}" ]]; then
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_RUN_REAL_BACKEND_TESTS >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_REAL_BACKEND_BASE_URL >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_REAL_BACKEND_VERIFICATION_CODE >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv NO_PROXY >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" launchctl unsetenv no_proxy >/dev/null 2>&1 || true
  fi

  if [[ -n "$SIMULATOR_VERIFICATION_CODE_FILE" && -n "${simulator_id:-}" ]]; then
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl spawn "$simulator_id" rm -f "$SIMULATOR_VERIFICATION_CODE_FILE" >/dev/null 2>&1 || true
  fi

  if [[ "$SIMULATOR_CREATED_BY_RUNNER" -eq 1 && -n "${simulator_id:-}" ]]; then
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl shutdown "$simulator_id" >/dev/null 2>&1 || true
    run_with_timeout "$DISCOVERY_TIMEOUT" xcrun simctl delete "$simulator_id" >/dev/null 2>&1 || true
  fi

  rm -f "$VERIFICATION_CODE_FILE"
}

trap cleanup_simulator_environment EXIT
chmod 600 "$VERIFICATION_CODE_FILE"
printf "%s" "$VERIFICATION_CODE" >"$VERIFICATION_CODE_FILE"
unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE
unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE

quote_command() {
  local quoted=()
  local arg previous_was_secret_name=0

  for arg in "$@"; do
    if [[ "$previous_was_secret_name" -eq 1 ]]; then
      arg="<redacted-file>"
      previous_was_secret_name=0
    else
      case "$arg" in
      MAVIO_TEST_VERIFICATION_CODE|MAVIO_REAL_BACKEND_VERIFICATION_CODE|MAVIO_TEST_VERIFICATION_CODE_FILE|MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE|SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE|SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE|MAVIO_TEST_BASE_URL|MAVIO_REAL_BACKEND_BASE_URL|SIMCTL_CHILD_MAVIO_TEST_BASE_URL|SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL)
        previous_was_secret_name=1
        ;;
      MAVIO_TEST_VERIFICATION_CODE=*|MAVIO_REAL_BACKEND_VERIFICATION_CODE=*)
        arg="${arg%%=*}=<redacted>"
        ;;
      MAVIO_TEST_VERIFICATION_CODE_FILE=*|MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE=*|SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE=*|SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE=*)
        arg="${arg%%=*}=<redacted-file>"
        ;;
      MAVIO_TEST_BASE_URL=*|MAVIO_REAL_BACKEND_BASE_URL=*|SIMCTL_CHILD_MAVIO_TEST_BASE_URL=*|SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL=*)
        arg="${arg%%=*}=<redacted-url>"
        ;;
      esac
    fi
    arg="$(redact_sensitive_text "$arg")"
    printf -v arg "%q" "$arg"
    quoted+=("$arg")
  done

  printf "%s" "${quoted[*]}"
}

redact_sensitive_text() {
  local text="$1"
  local value

  for value in \
    "${VERIFICATION_CODE_FILE:-}" \
    "${SIMULATOR_VERIFICATION_CODE_FILE:-}" \
    "${MAVIO_TEST_VERIFICATION_CODE_FILE:-}" \
    "${MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE:-}"; do
    if [[ -n "$value" ]]; then
      text="${text//$value/<redacted-file>}"
    fi
  done

  if [[ -n "${simulator_id:-}" ]]; then
    text="${text//$simulator_id/<redacted-device>}"
  fi
  for value in \
    "${ANDROID_SERIAL:-}" \
    "${MAVIO_ANDROID_DEVICE_ID:-}"; do
    if [[ -n "$value" ]]; then
      text="${text//$value/<redacted-device>}"
    fi
  done
  if [[ -n "${PROJECT:-}" ]]; then
    text="${text//$PROJECT/<redacted-path>}"
  fi
  if [[ -n "${repo_root:-}" ]]; then
    text="${text//$repo_root/<redacted-path>}"
  fi

  printf "%s" "$text"
}

redact_stream() {
  local line

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -n "${VERIFICATION_CODE:-}" ]]; then
      line="${line//$VERIFICATION_CODE/<redacted>}"
    fi
    if [[ -n "${BASE_URL:-}" ]]; then
      line="${line//$BASE_URL/<redacted-url>}"
    fi
    line="$(redact_sensitive_text "$line")"
    printf "%s\n" "$line"
  done | perl -pe 's/(MAVIO_TEST_VERIFICATION_CODE|MAVIO_REAL_BACKEND_VERIFICATION_CODE|mavioVerificationCode)=\S+/$1=<redacted>/g; s/(-P)?(MAVIO_TEST_VERIFICATION_CODE_FILE|MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE|SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE|SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE|mavioVerificationCodeFile|mavioRealBackendVerificationCodeFile)=\S+/${1}${2}=<redacted-file>/g; s/(file=)\S+/$1<redacted-file>/g; s/(MAVIO_TEST_BASE_URL|MAVIO_REAL_BACKEND_BASE_URL|SIMCTL_CHILD_MAVIO_TEST_BASE_URL|SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL)=\S+/$1=<redacted-url>/g; s/(id=)[A-Fa-f0-9-]{20,}/$1<redacted-device>/g; s/\bemulator-[0-9]+\b/<redacted-device>/g; s/(Bearer )[A-Za-z0-9._~+\/=-]+/$1<redacted>/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<redacted-email>/g;'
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

  local stdout_file stderr_file pid start now status
  stdout_file="$(mktemp)"
  stderr_file="$(mktemp)"
  timeout_temp_files+=("$stdout_file" "$stderr_file")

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
        redact_stream <"$stdout_file" >&2
      fi

      if [[ -s "$stderr_file" ]]; then
        printf "\n--- stderr ---\n" >&2
        redact_stream <"$stderr_file" >&2
      fi

      cleanup_timeout_temp_files "$stdout_file" "$stderr_file"
      return 124
    fi

    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  set -e

  if [[ -s "$stdout_file" ]]; then
    redact_stream <"$stdout_file"
  fi

  if [[ -s "$stderr_file" ]]; then
    redact_stream <"$stderr_file" >&2
  fi

  cleanup_timeout_temp_files "$stdout_file" "$stderr_file"
  return "$status"
}

assert_real_backend_xctest_results_json() {
  ruby -rjson -e '
    required = {
      "RealBackendLifecycleTests" => [
        "testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle()"
      ],
      "RealBackendAutoRefreshTests" => [
        "testProactiveRefreshFreshTokenSingleFlightAndReuse()"
      ],
      "RealBackendForcedLogoutReloginTests" => [
        "testInvalidatedSessionsForceLogoutAndCanRelogin()"
      ],
      "RealBackendSessionUITests" => [
        "testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()"
      ]
    }
    if ENV["MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS"] == "1"
      required["RealBackendSessionUITests"] <<
        "testExtendedRegistrationLoginAndPasswordResetFlows()"
    end
    suites_seen = {}
    tests_seen = Hash.new { |hash, suite| hash[suite] = {} }

    walk = lambda do |node, current_suite|
      next_suite = current_suite
      if node["nodeType"] == "Test Suite" && required.key?(node["name"])
        suite = node["name"]
        result = node["result"].to_s
        abort "error: real backend XCTest suite #{suite} did not pass: #{result}" unless result == "Passed"
        suites_seen[suite] = true
        next_suite = suite
      elsif node["nodeType"] == "Test Case" && required.fetch(current_suite, []).include?(node["name"])
        result = node["result"].to_s
        abort "error: real backend XCTest case #{current_suite}.#{node["name"]} did not pass: #{result}" unless result == "Passed"
        tests_seen[current_suite][node["name"]] = true
      end
      Array(node["children"]).each { |child| walk.call(child, next_suite) }
    end

    Array(JSON.parse(STDIN.read)["testNodes"]).each { |node| walk.call(node, nil) }
    missing = []
    required.each do |suite, tests|
      missing << suite unless suites_seen[suite]
      tests.each do |test|
        missing << "#{suite}.#{test}" unless tests_seen[suite][test]
      end
    end
    abort "error: real backend XCTest result bundle did not include required test(s): #{missing.join(", ")}" unless missing.empty?
  '
}

assert_real_backend_xctest_executed() {
  local result_bundle="$1"

  xcrun xcresulttool get test-results tests --path "$result_bundle" --compact |
    assert_real_backend_xctest_results_json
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
      SIMULATOR_CREATED_BY_RUNNER=1
    else
      exit "$?"
    fi
  fi
fi

printf "Base URL: present (redacted)\n"
printf "Verification code: present (redacted)\n"
printf "Simulator: selected\n"
printf "Project: configured\n"
printf "Scheme: %s\n" "$SCHEME"

printf "Booting simulator\n"
boot_simulator

printf "Waiting for simulator bootstatus\n"
run_with_timeout "$BOOT_TIMEOUT" xcrun simctl bootstatus "$simulator_id" -b

printf "Configuring simulator test environment\n"
SIMULATOR_ENV_CONFIGURED=1
SIMULATOR_VERIFICATION_CODE_FILE="/tmp/mavio-real-backend-env-cleanup-$$"
if [[ "${MAVIO_PARENT_SECRET_CLEANUP_MARKERS:-}" == "1" ]]; then
  printf "MAVIO_SIMULATOR_SECRET_CLEANUP simulator=%s file=%s\n" "$simulator_id" "$SIMULATOR_VERIFICATION_CODE_FILE"
else
  printf "MAVIO_SIMULATOR_SECRET_CLEANUP registered=true\n"
fi
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_TEST_VERIFICATION_CODE "$VERIFICATION_CODE"
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_RUN_REAL_BACKEND_TESTS 1
if [[ "${MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS:-}" == "1" ]]; then
  run_with_timeout "$DISCOVERY_TIMEOUT" \
    xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS 1
else
  run_with_timeout "$DISCOVERY_TIMEOUT" \
    xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS
fi
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv MAVIO_REAL_BACKEND_BASE_URL "$BASE_URL"
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv NO_PROXY '*'
run_with_timeout "$DISCOVERY_TIMEOUT" \
  xcrun simctl spawn "$simulator_id" launchctl setenv no_proxy '*'

printf "Running real backend XCTest\n"
cd "$repo_root"
export MAVIO_RUN_REAL_BACKEND_TESTS=1
export MAVIO_TEST_BASE_URL="$BASE_URL"
export MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE"
export MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL"
export SIMCTL_CHILD_MAVIO_RUN_REAL_BACKEND_TESTS=1
export SIMCTL_CHILD_MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS="${MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS:-0}"
export SIMCTL_CHILD_MAVIO_TEST_BASE_URL="$BASE_URL"
export SIMCTL_CHILD_NO_PROXY='*'
export SIMCTL_CHILD_no_proxy='*'
unset SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE
export SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL"

xcodebuild_log="$(mktemp)"
result_bundle_directory="$(mktemp -d)"
result_bundle="$result_bundle_directory/RealBackendLifecycle.xcresult"
timeout_temp_files+=("$xcodebuild_log")
if run_with_timeout "$TEST_TIMEOUT" \
  xcodebuild test \
      -project "$PROJECT" \
      -scheme "$SCHEME" \
      -destination "id=$simulator_id" \
      -only-testing:"MavioTests/RealBackendLifecycleTests" \
      -only-testing:"MavioTests/RealBackendAutoRefreshTests" \
      -only-testing:"MavioTests/RealBackendForcedLogoutReloginTests" \
      -only-testing:"MavioTests/RealBackendSessionUITests" \
      -parallel-testing-enabled NO \
      -resultBundlePath "$result_bundle" \
      CODE_SIGNING_ALLOWED=NO >"$xcodebuild_log" 2>&1; then
  xcodebuild_status=0
else
  xcodebuild_status="$?"
fi

cat "$xcodebuild_log"
if [[ "$xcodebuild_status" -ne 0 ]]; then
  cleanup_timeout_temp_files "$xcodebuild_log"
  rm -r "$result_bundle_directory"
  exit "$xcodebuild_status"
fi

assert_real_backend_xctest_executed "$result_bundle"
printf "Real backend XCTest CORE: PASS suites=4 requiredTests=4 skipped=0\n"
if [[ "${MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS:-}" == "1" ]]; then
  printf "Real backend XCTest EXTENDED: PASS requiredTests=1 skipped=0\n"
else
  printf "Real backend XCTest EXTENDED: SKIP requiredTests=1 reason=not-enabled\n"
fi
cleanup_timeout_temp_files "$xcodebuild_log"
rm -r "$result_bundle_directory"
