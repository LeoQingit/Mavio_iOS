#!/usr/bin/env bash
set -euo pipefail

DEFAULT_BASE_URL="https://testing.api.volosophy.ai"
MAX_VERIFICATION_CODE_FILE_BYTES=64
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
ANDROID_AVD_NAME="${MAVIO_ANDROID_AVD_NAME:-MavioNetworkApiTest}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
ANDROID_BOOT_TIMEOUT_SECONDS="${MAVIO_ANDROID_BOOT_TIMEOUT_SECONDS:-240}"
PHASE_CLEANUP_GRACE_SECONDS="${MAVIO_PHASE_CLEANUP_GRACE_SECONDS:-60}"
PHASE_TIMEOUT_MULTIPLIER="${MAVIO_PHASE_TIMEOUT_MULTIPLIER:-2}"
ANDROID_ADB_OPERATION_TIMEOUT_SECONDS="${MAVIO_ANDROID_ADB_OPERATION_TIMEOUT_SECONDS:-30}"

require_positive_integer() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "%s must be a positive integer, got '%s'.\n" "$name" "$value" >&2
    return 1
  fi
}

require_positive_integer "MAVIO_TEST_TIMEOUT_SECONDS" "$TEST_TIMEOUT_SECONDS"
require_positive_integer "MAVIO_ANDROID_BOOT_TIMEOUT_SECONDS" "$ANDROID_BOOT_TIMEOUT_SECONDS"
require_positive_integer "MAVIO_PHASE_CLEANUP_GRACE_SECONDS" "$PHASE_CLEANUP_GRACE_SECONDS"
require_positive_integer "MAVIO_PHASE_TIMEOUT_MULTIPLIER" "$PHASE_TIMEOUT_MULTIPLIER"
require_positive_integer "MAVIO_ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"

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

validate_android_gradle_wrapper() {
  if [[ ! -x "$ANDROID_REPO/Scripts/validate-gradle-wrapper.sh" ]]; then
    printf "missing Android Gradle wrapper validator. Set MAVIO_ANDROID_REPO to the Android repo path.\n" >&2
    return 1
  fi

  (cd "$ANDROID_REPO" && bash Scripts/validate-gradle-wrapper.sh)
}

run_android_gradle_with_timeout() {
  local timeout_seconds="$1"
  shift

  local private_root private_home private_gradle_home wrapper_name status errexit_was_set=0
  private_root="$(mktemp -d)"
  private_home="$private_root/home"
  private_gradle_home="$private_root/gradle-user-home"
  mkdir -p "$private_home" "$private_gradle_home" || {
    rm -rf "$private_root"
    return 1
  }
  wrapper_name="gradle""w"
  case "$-" in
    *e*) errexit_was_set=1; set +e ;;
  esac
  (
    trap 'rm -rf "$private_root"' EXIT INT TERM
    run_with_timeout "$timeout_seconds" \
      env \
        -u GRADLE_OPTS \
        -u JAVA_TOOL_OPTIONS \
        -u JDK_JAVA_OPTIONS \
        -u _JAVA_OPTIONS \
        HOME="$private_home" \
        GRADLE_USER_HOME="$private_gradle_home" \
        "$PWD/$wrapper_name" \
        "$@"
  )
  status="$?"
  rm -rf "$private_root"
  if [[ "$errexit_was_set" -eq 1 ]]; then
    set -e
  fi
  return "$status"
}

verification_code_source() {
  if [[ -n "${MAVIO_TEST_VERIFICATION_CODE_FILE:-}" ]]; then
    printf "MAVIO_TEST_VERIFICATION_CODE_FILE"
  elif [[ -n "${MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE:-}" ]]; then
    printf "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"
  elif [[ -n "${MAVIO_TEST_VERIFICATION_CODE:-}" ]]; then
    printf "MAVIO_TEST_VERIFICATION_CODE"
  elif [[ -n "${MAVIO_REAL_BACKEND_VERIFICATION_CODE:-}" ]]; then
    printf "MAVIO_REAL_BACKEND_VERIFICATION_CODE"
  elif [[ "${MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE:-}" == "1" ]]; then
    printf "local fallback"
  else
    printf "missing"
  fi
}

resolve_verification_code() {
  local code
  if [[ -n "${MAVIO_TEST_VERIFICATION_CODE_FILE:-}" ]]; then
    code="$(read_verification_code_file "$MAVIO_TEST_VERIFICATION_CODE_FILE")"
    printf "%s" "$code"
  elif [[ -n "${MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE:-}" ]]; then
    code="$(read_verification_code_file "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE")"
    printf "%s" "$code"
  elif [[ -n "${MAVIO_TEST_VERIFICATION_CODE:-}" ]]; then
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

BASE_URL="$(resolve_base_url)"
validate_base_url "$BASE_URL"
VERIFICATION_CODE="$(resolve_verification_code)"
VERIFICATION_CODE_SOURCE="$(verification_code_source)"
VERIFICATION_CODE_FILE="$(mktemp)"
timeout_temp_files=()
registered_ios_simulator_ids=()
registered_ios_simulator_secret_files=()
registered_android_device_serials=()
registered_android_device_secret_files=()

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

register_ios_simulator_secret_cleanup() {
  local simulator_id="$1"
  local secret_file="$2"
  local index

  if [[ -z "$simulator_id" || -z "$secret_file" ]]; then
    return
  fi

  for index in "${!registered_ios_simulator_ids[@]}"; do
    if [[ "${registered_ios_simulator_ids[$index]}" == "$simulator_id" &&
          "${registered_ios_simulator_secret_files[$index]}" == "$secret_file" ]]; then
      return
    fi
  done

  registered_ios_simulator_ids+=("$simulator_id")
  registered_ios_simulator_secret_files+=("$secret_file")
}

register_android_device_secret_cleanup() {
  local device_serial="$1"
  local secret_file="$2"
  local index

  if [[ -z "$device_serial" || -z "$secret_file" ]]; then
    return
  fi

  for index in "${!registered_android_device_serials[@]}"; do
    if [[ "${registered_android_device_serials[$index]}" == "$device_serial" &&
          "${registered_android_device_secret_files[$index]}" == "$secret_file" ]]; then
      return
    fi
  done

  registered_android_device_serials+=("$device_serial")
  registered_android_device_secret_files+=("$secret_file")
}

cleanup_registered_ios_simulator_secrets() {
  local env_name index simulator_id secret_file simulator_data_home simulator_host_file

  for index in "${!registered_ios_simulator_ids[@]}"; do
    simulator_id="${registered_ios_simulator_ids[$index]}"
    secret_file="${registered_ios_simulator_secret_files[$index]}"
    for env_name in \
      MAVIO_RUN_REAL_BACKEND_TESTS \
      MAVIO_REAL_BACKEND_BASE_URL \
      MAVIO_REAL_BACKEND_VERIFICATION_CODE \
      MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE \
      MAVIO_TEST_VERIFICATION_CODE \
      MAVIO_TEST_VERIFICATION_CODE_FILE \
      NO_PROXY \
      no_proxy; do
      if declare -F run_with_timeout >/dev/null; then
        run_with_timeout "$PHASE_CLEANUP_GRACE_SECONDS" \
          xcrun simctl spawn "$simulator_id" launchctl unsetenv "$env_name" >/dev/null 2>&1 || true
      else
        xcrun simctl spawn "$simulator_id" launchctl unsetenv "$env_name" >/dev/null 2>&1 || true
      fi
    done

    if declare -F run_with_timeout >/dev/null; then
      run_with_timeout "$PHASE_CLEANUP_GRACE_SECONDS" \
        xcrun simctl spawn "$simulator_id" rm -f "$secret_file" >/dev/null 2>&1 || true
    else
      xcrun simctl spawn "$simulator_id" rm -f "$secret_file" >/dev/null 2>&1 || true
    fi

    simulator_data_home="$(xcrun simctl getenv "$simulator_id" HOME 2>/dev/null || true)"
    case "$simulator_data_home" in
      */CoreSimulator/Devices/"$simulator_id"/data)
        simulator_host_file="${simulator_data_home}${secret_file}"
        rm -f "$simulator_host_file" 2>/dev/null || true
        ;;
    esac
  done

  registered_ios_simulator_ids=()
  registered_ios_simulator_secret_files=()
}

cleanup_registered_android_device_secrets() {
  local index device_serial secret_file run_as_file

  if [[ -z "${ADB:-}" || ! -x "$ADB" ]]; then
    registered_android_device_serials=()
    registered_android_device_secret_files=()
    return
  fi

  for index in "${!registered_android_device_serials[@]}"; do
    device_serial="${registered_android_device_serials[$index]}"
    secret_file="${registered_android_device_secret_files[$index]}"
    run_as_file="${secret_file#/data/data/com.mavio.androidtest/}"
    if declare -F run_with_timeout >/dev/null; then
      run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" \
        "$ADB" -s "$device_serial" shell run-as com.mavio.androidtest rm -f "$run_as_file" >/dev/null 2>&1 || true
    else
      "$ADB" -s "$device_serial" shell run-as com.mavio.androidtest rm -f "$run_as_file" >/dev/null 2>&1 || true
    fi
  done

  registered_android_device_serials=()
  registered_android_device_secret_files=()
}

cleanup_cross_platform_environment() {
  cleanup_timeout_temp_files
  cleanup_registered_ios_simulator_secrets
  cleanup_registered_android_device_secrets
  if declare -F cleanup_emulator >/dev/null; then
    cleanup_emulator
  elif [[ -n "${EMULATOR_PID:-}" ]]; then
    kill "$EMULATOR_PID" 2>/dev/null || true
  fi
  rm -f "$VERIFICATION_CODE_FILE"
}
trap cleanup_cross_platform_environment EXIT
chmod 600 "$VERIFICATION_CODE_FILE"
printf "%s" "$VERIFICATION_CODE" >"$VERIFICATION_CODE_FILE"
unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE
unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE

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
    arg="$(redact_command_argument "$arg")"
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
    "${MAVIO_TEST_VERIFICATION_CODE_FILE:-}" \
    "${MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE:-}"; do
    if [[ -n "$value" ]]; then
      text="${text//$value/<redacted-file>}"
    fi
  done

  for value in \
    "${ANDROID_SERIAL:-}" \
    "${MAVIO_ANDROID_DEVICE_ID:-}"; do
    if [[ -n "$value" ]]; then
      text="${text//$value/<redacted-device>}"
    fi
  done

  for value in \
    "${IOS_REPO:-}" \
    "${ANDROID_REPO:-}" \
    "${ANDROID_HOME_RESOLVED:-}" \
    "${ADB:-}" \
    "${EMULATOR:-}" \
    "${LOG_DIR:-}"; do
    if [[ -n "$value" ]]; then
      text="${text//$value/<redacted-path>}"
    fi
  done

  printf "%s" "$text"
}

redact_command_argument() {
  local arg="$1"

  case "$arg" in
    MAVIO_TEST_VERIFICATION_CODE=*|MAVIO_REAL_BACKEND_VERIFICATION_CODE=*|*mavioVerificationCode=*)
      printf "%s" "${arg%%=*}=<redacted>"
      ;;
    MAVIO_TEST_VERIFICATION_CODE_FILE=*|MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE=*|SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE=*|SIMCTL_CHILD_MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE=*|mavioVerificationCodeFile=*|mavioRealBackendVerificationCodeFile=*|-PmavioVerificationCodeFile=*|-PmavioRealBackendVerificationCodeFile=*)
      printf "%s" "${arg%%=*}=<redacted-file>"
      ;;
    MAVIO_TEST_BASE_URL=*|MAVIO_REAL_BACKEND_BASE_URL=*|SIMCTL_CHILD_MAVIO_TEST_BASE_URL=*|SIMCTL_CHILD_MAVIO_REAL_BACKEND_BASE_URL=*)
      printf "%s" "${arg%%=*}=<redacted-url>"
      ;;
    *)
      printf "%s" "$arg"
      ;;
  esac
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

redact_stream_preserving_secret_cleanup_markers() {
  local line

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^MAVIO_SIMULATOR_SECRET_CLEANUP[[:space:]]+simulator=[^[:space:]]+[[:space:]]+file=[^[:space:]]+$ ]] ||
       [[ "$line" =~ ^MAVIO_ANDROID_SECRET_CLEANUP[[:space:]]+serial=[^[:space:]]+[[:space:]]+file=[^[:space:]]+$ ]]; then
      printf "%s\n" "$line"
    else
      printf "%s\n" "$line" | redact_stream
    fi
  done
}

collect_phase_secret_cleanup_markers() {
  local log_file="$1"
  local line

  if [[ ! -f "$log_file" ]]; then
    return
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^MAVIO_SIMULATOR_SECRET_CLEANUP[[:space:]]+simulator=([^[:space:]]+)[[:space:]]+file=([^[:space:]]+)$ ]]; then
      register_ios_simulator_secret_cleanup "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
    elif [[ "$line" =~ ^MAVIO_ANDROID_SECRET_CLEANUP[[:space:]]+serial=([^[:space:]]+)[[:space:]]+file=([^[:space:]]+)$ ]]; then
      register_android_device_secret_cleanup "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
    fi
  done <"$log_file"
}

redact_phase_secret_cleanup_markers() {
  local log_file="$1"

  if [[ ! -f "$log_file" ]]; then
    return
  fi

  perl -0pi -e '
    s/^MAVIO_SIMULATOR_SECRET_CLEANUP[ \t]+simulator=\S+[ \t]+file=\S+$/MAVIO_SIMULATOR_SECRET_CLEANUP registered=true/gm;
    s/^MAVIO_ANDROID_SECRET_CLEANUP[ \t]+serial=\S+[ \t]+file=\S+$/MAVIO_ANDROID_SECRET_CLEANUP registered=true/gm;
  ' "$log_file"
}

terminate_timed_out_process() {
  local pid="$1"
  local grace_seconds="${PHASE_CLEANUP_GRACE_SECONDS:-60}"

  kill -TERM -- "-$pid" 2>/dev/null || true
  kill -TERM "$pid" 2>/dev/null || true
  sleep "$grace_seconds"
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
        if [[ "${MAVIO_PRESERVE_SECRET_CLEANUP_MARKERS:-0}" == "1" || "${MAVIO_PARENT_SECRET_CLEANUP_MARKERS:-0}" == "1" ]]; then
          redact_stream_preserving_secret_cleanup_markers <"$stdout_file" >&2
        else
          redact_stream <"$stdout_file" >&2
        fi
      fi

      if [[ -s "$stderr_file" ]]; then
        printf "\n--- stderr ---\n" >&2
        if [[ "${MAVIO_PRESERVE_SECRET_CLEANUP_MARKERS:-0}" == "1" || "${MAVIO_PARENT_SECRET_CLEANUP_MARKERS:-0}" == "1" ]]; then
          redact_stream_preserving_secret_cleanup_markers <"$stderr_file" >&2
        else
          redact_stream <"$stderr_file" >&2
        fi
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
    if [[ "${MAVIO_PRESERVE_SECRET_CLEANUP_MARKERS:-0}" == "1" || "${MAVIO_PARENT_SECRET_CLEANUP_MARKERS:-0}" == "1" ]]; then
      redact_stream_preserving_secret_cleanup_markers <"$stdout_file"
    else
      redact_stream <"$stdout_file"
    fi
  fi

  if [[ -s "$stderr_file" ]]; then
    if [[ "${MAVIO_PRESERVE_SECRET_CLEANUP_MARKERS:-0}" == "1" || "${MAVIO_PARENT_SECRET_CLEANUP_MARKERS:-0}" == "1" ]]; then
      redact_stream_preserving_secret_cleanup_markers <"$stderr_file" >&2
    else
      redact_stream <"$stderr_file" >&2
    fi
  fi

  cleanup_timeout_temp_files "$stdout_file" "$stderr_file"
  return "$status"
}

assert_junit_test_executed() {
  local xml_glob="$1"
  local class_name="$2"
  local method_name="$3"
  local phase_started_at="$4"
  local label="$5"

  ruby -rrexml/document -e '
    pattern, class_name, method_name, phase_started_at, label = ARGV
    files = Dir.glob(pattern)
    abort "error: #{label} produced no JUnit XML files matching #{pattern}" if files.empty?

    matched_tests = 0
    matched_skipped = 0
    matched_failed = 0
    files.each do |path|
      next if File.mtime(path).to_i < phase_started_at.to_i
      document = REXML::Document.new(File.read(path))
      document.elements.each("//testcase") do |testcase|
        next unless testcase.attributes["classname"].to_s == class_name
        next unless testcase.attributes["name"].to_s == method_name

        matched_tests += 1
        matched_skipped += 1 if testcase.elements["skipped"]
        matched_failed += 1 if testcase.elements["failure"] || testcase.elements["error"]
      end
    end

    abort "error: #{label} did not execute #{class_name}.#{method_name} in fresh JUnit XML" if matched_tests.zero?
    abort "error: #{label} skipped #{matched_skipped} #{class_name}.#{method_name} test(s)" if matched_skipped.positive?
    abort "error: #{label} failed #{matched_failed} #{class_name}.#{method_name} test(s)" if matched_failed.positive?
  ' "$xml_glob" "$class_name" "$method_name" "$phase_started_at" "$label"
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

  local phase_function log_file status outer_timeout_seconds
  phase_function="$1"
  log_file="$LOG_DIR/$(phase_log_name "$name").log"
  outer_timeout_seconds="$(phase_outer_timeout_seconds "$phase_function" "$timeout_seconds")"

  printf "\n==> %s\n" "$name"
  printf "Log: %s\n" "$(basename "$log_file")"

  set +e
  MAVIO_PRESERVE_SECRET_CLEANUP_MARKERS=1 run_with_timeout "$outer_timeout_seconds" \
    env \
      -u MAVIO_TEST_VERIFICATION_CODE \
      -u MAVIO_REAL_BACKEND_VERIFICATION_CODE \
	      -u MAVIO_TEST_VERIFICATION_CODE_FILE \
	      -u MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE \
	      MAVIO_TEST_LOG_DIR="$LOG_DIR" \
	      MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE" \
	      MAVIO_PARENT_SECRET_CLEANUP_MARKERS=1 \
	      "$BASH" "$SCRIPT_PATH" __run_phase_function "$@" >"$log_file" 2>&1
  status="$?"
  set -e
  collect_phase_secret_cleanup_markers "$log_file"
  redact_phase_secret_cleanup_markers "$log_file"

  if [[ "$status" -eq 0 ]]; then
    printf "PASS %s\n" "$name"
    record_phase "$name" "PASS" "$log_file"
  else
    printf "FAIL %s (status %s)\n" "$name" "$status" >&2
    printf "Last log lines from %s:\n" "$(basename "$log_file")" >&2
    tail -n 80 "$log_file" >&2 || true
    record_phase "$name" "FAIL" "$log_file"
  fi

  return "$status"
}

phase_outer_timeout_seconds() {
  local phase_function="$1"
  local timeout_seconds="$2"

  case "$phase_function" in
    android_instrumentation)
      printf "%s" "$((ANDROID_BOOT_TIMEOUT_SECONDS * 2 + timeout_seconds * 2 + ANDROID_ADB_OPERATION_TIMEOUT_SECONDS * 6 + PHASE_CLEANUP_GRACE_SECONDS * 3))"
      ;;
    ios_app_xctest)
      printf "%s" "$((timeout_seconds * 2 + PHASE_CLEANUP_GRACE_SECONDS * 2))"
      ;;
    *)
      printf "%s" "$((timeout_seconds * PHASE_TIMEOUT_MULTIPLIER + PHASE_CLEANUP_GRACE_SECONDS))"
      ;;
  esac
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
  printf "Log: %s\n" "$(basename "$log_file")"
  record_phase "$name" "SKIP" "$log_file"
}

print_summary() {
  local failed=0
  local index

  printf "\n== Cross-platform real backend summary ==\n"
  printf "Base URL: present (redacted)\n"
  printf "Logs: configured\n"

  for index in "${!phase_names[@]}"; do
    printf "%-32s %-5s %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "$(basename "${phase_logs[$index]}")"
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
      printf "%s\n" "- $name: command='$(phase_command_label "$name")' log='$(basename "${phase_logs[$index]}")'"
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
    printf "Local toolchain likely. Fix the preflight failure before interpreting backend or platform behavior. Log: %s\n" "$(basename "$(phase_log "preflight")")"
    print_failed_phase_context
    return
  fi

  if [[ "$ios_cli" == "FAIL" && "$android_jvm" == "FAIL" ]]; then
    printf "Backend contract or backend availability likely. Both fast control groups failed against the configured base URL (redacted).\n"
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

wait_for_emulator_exit() {
  local timeout_seconds="$1"
  local start now
  start="$(date +%s)"

  while kill -0 "$EMULATOR_PID" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      return 1
    fi
    sleep 1
  done

  return 0
}

cleanup_emulator() {
  if [[ -z "$EMULATOR_PID" ]]; then
    return
  fi

  if [[ -x "$ADB" ]]; then
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" "$ADB" emu kill >/dev/null 2>&1 || true
    if wait_for_emulator_exit "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"; then
      EMULATOR_PID=""
      return
    fi
  fi

  kill -TERM "$EMULATOR_PID" 2>/dev/null || true
  if ! wait_for_emulator_exit "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"; then
    kill -KILL "$EMULATOR_PID" 2>/dev/null || true
    wait_for_emulator_exit "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" || true
  fi
  EMULATOR_PID=""
}

java_major_version() {
  local version="$1"

  printf "%s" "$version" | sed -E 's/^1\.([0-9]+).*/\1/; s/^([0-9]+).*/\1/'
}

resolve_compatible_jdk() {
  local java_home java_version

  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]]; then
    java_version="$("$JAVA_HOME/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')"
    if [[ "$(java_major_version "$java_version")" -ge 17 ]]; then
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
    if [[ "$(java_major_version "$java_version")" -ge 17 ]]; then
      return 0
    fi
  fi

  return 1
}

preflight() {
  printf "Base URL: present (redacted)\n"
  printf "Verification code: present (%s, redacted)\n" "$VERIFICATION_CODE_SOURCE"
  printf "iOS repo: configured\n"
  printf "Android repo: configured\n"
  printf "Android SDK: configured\n"
  printf "Android AVD: %s\n" "$ANDROID_AVD_NAME"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Android boot timeout: %ss\n" "$ANDROID_BOOT_TIMEOUT_SECONDS"
  printf "Logs: configured\n"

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
    printf "missing Android Gradle wrapper. Set MAVIO_ANDROID_REPO to the Android repo path.\n" >&2
    return 1
  fi

  if [[ ! -d "$ANDROID_HOME_RESOLVED" ]]; then
    printf "missing Android SDK. Export ANDROID_HOME, ANDROID_SDK_ROOT, or MAVIO_ANDROID_HOME.\n" >&2
    return 1
  fi

  if [[ ! -x "$ADB" ]]; then
    printf "missing adb. Install Android SDK platform-tools or fix Android SDK env vars.\n" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1" ]]; then
    printf "Device phases are skipped by MAVIO_SKIP_DEVICE_TESTS=1; skipping Android emulator check.\n"
  elif [[ ! -x "$EMULATOR" ]]; then
    printf "missing emulator. Install Android Emulator or fix Android SDK env vars.\n" >&2
    return 1
  fi

  local compatible_java_home
  if ! compatible_java_home="$(resolve_compatible_jdk)"; then
    printf "missing compatible JDK. Install JDK 17 or newer, or export JAVA_HOME before running Android Gradle tests.\n" >&2
    return 1
  fi
  if [[ -n "$compatible_java_home" ]]; then
    export JAVA_HOME="$compatible_java_home"
    export PATH="$JAVA_HOME/bin:$PATH"
  fi
}

collect_android_diagnostics() {
  local prefix="$1"

  run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" \
    "$ADB" devices -l 2>&1 | redact_stream >"$LOG_DIR/${prefix}_adb_devices.log" || true
  run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" \
    "$ADB" logcat -d -t 300 2>&1 | redact_stream >"$LOG_DIR/${prefix}_logcat.log" || true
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
    printf "Using Android device from MAVIO_ANDROID_DEVICE_ID=<redacted-device>\n"
    set +e
    run_with_timeout "$ANDROID_BOOT_TIMEOUT_SECONDS" "$ADB" -s "$MAVIO_ANDROID_DEVICE_ID" wait-for-device
    status="$?"
    set -e
    if [[ "$status" -ne 0 ]]; then
      printf "Timed out or failed waiting for Android device <redacted-device> (status %s).\n" "$status" >&2
      collect_android_diagnostics "android_selected_device_failure"
      return "$status"
    fi
    export ANDROID_SERIAL="$MAVIO_ANDROID_DEVICE_ID"
    return 0
  fi

  booted="$("$ADB" devices | awk 'NR > 1 && $2 == "device" { print $1; exit }')"
  if [[ -n "$booted" ]]; then
    printf "Using booted Android device <redacted-device>\n"
    export ANDROID_SERIAL="$booted"
    return 0
  fi

  if ! "$EMULATOR" -list-avds | grep -qx "$ANDROID_AVD_NAME"; then
    "$ADB" devices -l 2>&1 | redact_stream >"$LOG_DIR/android_devices_no_booted_device.log" || true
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
      MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS="${MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS:-0}" \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE" \
      .build/debug/MavioBackendSmoke
}

android_jvm_smoke() {
  cd "$ANDROID_REPO"
  local phase_started_at
  phase_started_at="$(date +%s)"
  rm -rf "$ANDROID_REPO/mavio-network/build/test-results/test"
  validate_android_gradle_wrapper
  MAVIO_RUN_REAL_BACKEND_TESTS=1 \
    MAVIO_TEST_BASE_URL="$BASE_URL" \
    MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE" \
    MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    run_android_gradle_with_timeout "$TEST_TIMEOUT_SECONDS" \
      --no-daemon \
      --dependency-verification strict \
      --rerun-tasks \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
  assert_junit_test_executed "$ANDROID_REPO/mavio-network/build/test-results/test/TEST-*.xml" \
    "com.mavio.network.RealBackendLifecycleSmokeTest" \
    "real backend disposable account lifecycle" \
    "$phase_started_at" \
    "Android JVM smoke"
}

ios_app_xctest() {
  local local_secret_file status
  local_secret_file="$(mktemp)"
  cleanup_ios_secret_file() {
    rm -f "$local_secret_file"
  }
  trap cleanup_ios_secret_file RETURN INT TERM
  chmod 600 "$local_secret_file"
  printf "%s" "$VERIFICATION_CODE" >"$local_secret_file"

  cd "$IOS_REPO"
  set +e
  run_with_timeout "$TEST_TIMEOUT_SECONDS" \
    env \
      MAVIO_RUN_REAL_BACKEND_TESTS=1 \
      MAVIO_TEST_BASE_URL="$BASE_URL" \
      MAVIO_TEST_VERIFICATION_CODE_FILE="$local_secret_file" \
      MAVIO_REAL_BACKEND_BASE_URL="$BASE_URL" \
      MAVIO_REAL_BACKEND_TEST_TIMEOUT="$TEST_TIMEOUT_SECONDS" \
      Scripts/run-real-backend-tests.sh
  status="$?"
  set -e
  cleanup_ios_secret_file
  trap - RETURN INT TERM
  return "$status"
}

android_instrumentation() {
  ensure_android_device
  "$ADB" devices -l 2>&1 | redact_stream >"$LOG_DIR/android_devices_before_instrumentation.log" || true
  local local_secret_file device_secret_file phase_started_at
  phase_started_at="$(date +%s)"
  local_secret_file="$(mktemp)"
  device_secret_file="/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt"
  if [[ -z "${ANDROID_SERIAL:-}" ]]; then
    ANDROID_SERIAL="$("$ADB" get-serialno 2>/dev/null | tr -d '\r' || true)"
    export ANDROID_SERIAL
  fi
  printf "MAVIO_ANDROID_SECRET_CLEANUP serial=%s file=%s\n" "${ANDROID_SERIAL:-}" "$device_secret_file"
  rm -rf "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected"
  adb_run_as_with_timeout() {
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" \
      "$ADB" shell run-as com.mavio.androidtest "$@"
  }
  cleanup_android_secret_file() {
    rm -f "$local_secret_file"
    adb_run_as_with_timeout rm -f files/mavio-real-backend-verification-code.txt >/dev/null 2>&1 || true
  }
  trap cleanup_android_secret_file RETURN INT TERM
  chmod 600 "$local_secret_file"
  printf "%s" "$VERIFICATION_CODE" >"$local_secret_file"

  cd "$ANDROID_REPO"
  validate_android_gradle_wrapper
  MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    run_android_gradle_with_timeout "$TEST_TIMEOUT_SECONDS" \
      --no-daemon \
      --dependency-verification strict \
      --rerun-tasks \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-android-test-host:installDebug \
      :mavio-android-test-host:installDebugAndroidTest || {
          cleanup_android_secret_file
          return 1
        }

  adb_run_as_with_timeout mkdir -p files >"$LOG_DIR/android_verification_code_push.log" 2>&1 || {
    cleanup_android_secret_file
    return 1
  }
  adb_run_as_with_timeout sh -c 'umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt' <"$local_secret_file" >>"$LOG_DIR/android_verification_code_push.log" 2>&1 || {
    cleanup_android_secret_file
    return 1
  }
  rm -f "$local_secret_file"

  set +e
  validate_android_gradle_wrapper || {
    cleanup_android_secret_file
    set -e
    return 1
  }
  MAVIO_RUN_REAL_BACKEND_TESTS=1 \
    MAVIO_TEST_BASE_URL="$BASE_URL" \
    MAVIO_TEST_VERIFICATION_CODE_FILE="$device_secret_file" \
    MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    run_android_gradle_with_timeout "$TEST_TIMEOUT_SECONDS" \
      --no-daemon \
      --dependency-verification strict \
      --rerun-tasks \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-android-test-host:connectedDebugAndroidTest
  local status="$?"
  set -e
  cleanup_android_secret_file
  trap - RETURN INT TERM

  if [[ "$status" -ne 0 ]]; then
    collect_android_diagnostics "android_instrumentation_failure"
  else
    assert_junit_test_executed "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected/**/*.xml" \
      "com.mavio.androidtest.RealBackendInstrumentedTest" \
      "realBackendDisposableAccountLifecycle" \
      "$phase_started_at" \
      "Android instrumentation"
  fi

  return "$status"
}

if [[ "${1:-}" == "__run_phase_function" ]]; then
  shift
  "$@"
  exit "$?"
fi

final_status=0

if [[ "${MAVIO_RELEASE_GATE:-}" == "1" && "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1" ]]; then
  printf "error: refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1.\n" >&2
  print_summary || true
  exit 1
fi

if [[ "${MAVIO_RELEASE_GATE:-}" == "1" && "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
  printf "error: refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_IOS=1.\n" >&2
  print_summary || true
  exit 1
fi

if [[ "${MAVIO_RELEASE_GATE:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
  printf "error: refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
  print_summary || true
  exit 1
fi

run_phase "preflight" 120 preflight || {
  print_summary || true
  exit 1
}

if [[ "${MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
  printf "error: refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
  print_summary || true
  exit 1
fi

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
