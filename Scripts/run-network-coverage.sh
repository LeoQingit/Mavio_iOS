#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
DISCOVERY_TIMEOUT_SECONDS="${MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS:-45}"
TERMINATION_GRACE_SECONDS="${MAVIO_COVERAGE_TERMINATION_GRACE_SECONDS:-15}"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.network-test-logs/coverage/$(date +%Y%m%d-%H%M%S)-$$}"
ARTIFACT_DIR="$LOG_DIR/artifacts"
IOS_PACKAGE_ARTIFACT_DIR="$ARTIFACT_DIR/ios-package"
IOS_APP_RESULT_BUNDLE="$ARTIFACT_DIR/Mavio-Network.xcresult"
if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
  IOS_PACKAGE_COVERAGE_MIN_PERCENT="80.0"
  IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT="$IOS_PACKAGE_COVERAGE_MIN_PERCENT"
  IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS="Packages/MavioNetwork/Sources/MavioNetwork/Auth/:Packages/MavioNetwork/Sources/MavioNetwork/Core/RequestEpochFencing.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift"
  IOS_APP_COVERAGE_TARGET_NAME="Mavio.app"
  IOS_APP_COVERAGE_MIN_PERCENT="80.0"
  IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT="$IOS_APP_COVERAGE_MIN_PERCENT"
  IOS_APP_CRITICAL_COVERAGE_PATTERNS="Mavio/Networking/:Mavio/Requests/:Mavio/App/ContentView.swift:Mavio/Domain/UserCore.swift"
else
  IOS_PACKAGE_COVERAGE_MIN_PERCENT="${MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT:-80.0}"
  IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT="${MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT:-$IOS_PACKAGE_COVERAGE_MIN_PERCENT}"
  IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS="${MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS:-Packages/MavioNetwork/Sources/MavioNetwork/Auth/:Packages/MavioNetwork/Sources/MavioNetwork/Core/RequestEpochFencing.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift}"
  IOS_APP_COVERAGE_TARGET_NAME="${MAVIO_IOS_APP_COVERAGE_TARGET_NAME:-Mavio.app}"
  IOS_APP_COVERAGE_MIN_PERCENT="${MAVIO_IOS_APP_COVERAGE_MIN_PERCENT:-80.0}"
  IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT="${MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT:-$IOS_APP_COVERAGE_MIN_PERCENT}"
  IOS_APP_CRITICAL_COVERAGE_PATTERNS="${MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS:-Mavio/Networking/:Mavio/Requests/:Mavio/App/ContentView.swift:Mavio/Domain/UserCore.swift}"
fi
ANDROID_ARTIFACT_DIR="$ARTIFACT_DIR/android"

phase_names=()
phase_statuses=()
phase_logs=()

mkdir -p "$ARTIFACT_DIR"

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
validate_positive_integer "MAVIO_COVERAGE_TERMINATION_GRACE_SECONDS" "$TERMINATION_GRACE_SECONDS"

strict_network_evidence_enabled() {
  [[ "${MAVIO_NETWORK_STRICT_EVIDENCE:-}" == "1" ]]
}

enforce_strict_network_evidence_preflight() {
  local forbidden_coverage_policy_env=(
    MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT
    MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT
    MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS
    MAVIO_IOS_APP_COVERAGE_TARGET_NAME
    MAVIO_IOS_APP_COVERAGE_MIN_PERCENT
    MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT
    MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS
  )
  local env_name

  if ! strict_network_evidence_enabled; then
    return 0
  fi

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    printf "error: refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and MAVIO_SKIP_IOS=1.\n" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "error: refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
    return 1
  fi

  for env_name in "${forbidden_coverage_policy_env[@]}"; do
    if [[ -n "${!env_name+x}" ]]; then
      printf "error: refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and %s override.\n" "$env_name" >&2
      return 1
    fi
  done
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

validate_android_gradle_wrapper() {
  if [[ ! -x "$ANDROID_REPO/Scripts/validate-gradle-wrapper.sh" ]]; then
    printf "error: missing Android Gradle wrapper validator at %s/Scripts/validate-gradle-wrapper.sh. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  (cd "$ANDROID_REPO" && bash Scripts/validate-gradle-wrapper.sh)
}

run_android_gradle() {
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
    env \
      -u GRADLE_OPTS \
      -u JAVA_TOOL_OPTIONS \
      -u JDK_JAVA_OPTIONS \
      -u _JAVA_OPTIONS \
      HOME="$private_home" \
      GRADLE_USER_HOME="$private_gradle_home" \
      "$PWD/$wrapper_name" "$@"
  )
  status="$?"
  rm -rf "$private_root"
  if [[ "$errexit_was_set" -eq 1 ]]; then
    set -e
  fi
  return "$status"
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
  MAVIO_TEST_LOG_DIR="$LOG_DIR" run_with_timeout "$TEST_TIMEOUT_SECONDS" "$BASH" "$0" __run_phase "$function_name" >"$log_file" 2>&1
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

java_major_version() {
  local version="$1"

  printf "%s" "$version" | sed -E 's/^1\.([0-9]+).*/\1/; s/^([0-9]+).*/\1/'
}

require_jdk17() {
  local java_home

  if java_home="$(find_jdk17_home)"; then
    export JAVA_HOME="$java_home"
    return 0
  fi

  printf "error: missing JDK 17. Install JDK 17 or export an exact Java 17 JAVA_HOME before running Android Gradle tests.\n" >&2
  return 1
}

find_jdk17_home() {
  local candidate java_home
  local -a candidates=()

  [[ -n "${JAVA_HOME:-}" ]] && candidates+=("$JAVA_HOME")
  java_home="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
  [[ -n "$java_home" ]] && candidates+=("$java_home")
  candidates+=("/opt/homebrew/opt/openjdk@17" "/usr/local/opt/openjdk@17")
  if command -v brew >/dev/null 2>&1; then
    java_home="$(brew --prefix openjdk@17 2>/dev/null || true)"
    [[ -n "$java_home" ]] && candidates+=("$java_home")
  fi

  for candidate in "${candidates[@]}"; do
    if jdk_home_is_exact_17 "$candidate"; then
      printf "%s" "$candidate"
      return 0
    fi
  done
  java_home_from_path
}

jdk_home_is_exact_17() {
  local candidate="$1"
  local java_version

  [[ -n "$candidate" && -x "$candidate/bin/java" ]] || return 1
  java_version="$("$candidate/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
  [[ "$(java_major_version "$java_version")" == "17" ]]
}

java_home_from_path() {
  local java_bin java_home java_version

  java_bin="$(command -v java 2>/dev/null || true)"
  [[ -n "$java_bin" ]] || return 1
  java_version="$("$java_bin" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
  [[ "$(java_major_version "$java_version")" == "17" ]] || return 1
  java_home="$("$java_bin" -XshowSettings:properties -version 2>&1 | awk -F '=' '/^[[:space:]]*java.home[[:space:]]*=/ { sub(/^[[:space:]]+/, "", $2); sub(/[[:space:]]+$/, "", $2); print $2; exit }')"
  jdk_home_is_exact_17 "$java_home" || return 1
  printf "%s" "$java_home"
}

copy_if_exists() {
  local source="$1"
  local destination="$2"

  if [[ -e "$source" ]]; then
    mkdir -p "$(dirname "$destination")"
    cp -R "$source" "$destination"
  fi
}

enforce_ios_app_coverage_threshold() {
  local report_json="$1"
  local target_name="$2"
  local minimum_percent="$3"

  ruby -rjson -rpathname -e '
    report_path, target_name, minimum_text = ARGV

    minimum = Float(minimum_text)
    if minimum < 0.0 || minimum > 100.0
      warn "error: coverage minimum must be between 0 and 100, got #{minimum_text}"
      exit 2
    end

    report = JSON.parse(File.read(report_path))
    target = report.fetch("targets", []).find { |candidate| candidate.fetch("name", nil) == target_name }
    unless target
      names = report.fetch("targets", []).map { |candidate| candidate.fetch("name", "<unknown>") }.join(", ")
      warn "error: coverage target #{target_name.inspect} was not found. Available targets: #{names}"
      exit 2
    end

    percent = target.fetch("lineCoverage").to_f * 100.0
    covered = target.fetch("coveredLines", "?")
    executable = target.fetch("executableLines", "?")
    puts format("iOS app coverage for %s: %.2f%% (%s/%s), minimum %.2f%%", target_name, percent, covered, executable, minimum)

    if percent + 0.000001 < minimum
      warn format("error: iOS app coverage %.2f%% is below minimum %.2f%%", percent, minimum)
      exit 1
    end
  ' "$report_json" "$target_name" "$minimum_percent"
}

enforce_ios_app_critical_coverage_threshold() {
  local report_json="$1"
  local target_name="$2"
  local minimum_percent="$3"
  local critical_patterns="$4"
  local repo_root="${5:-}"

  ruby -rjson -rpathname -e '
    report_path, target_name, minimum_text, pattern_text, repo_root = ARGV

    minimum = Float(minimum_text)
    if minimum < 0.0 || minimum > 100.0
      warn "error: critical coverage minimum must be between 0 and 100, got #{minimum_text}"
      exit 2
    end

    patterns = pattern_text.split(":").map(&:strip).reject(&:empty?)
    if patterns.empty?
      warn "error: at least one iOS app critical coverage pattern is required"
      exit 2
    end

    report = JSON.parse(File.read(report_path))
    target = report.fetch("targets", []).find { |candidate| candidate.fetch("name", nil) == target_name }
    unless target
      names = report.fetch("targets", []).map { |candidate| candidate.fetch("name", "<unknown>") }.join(", ")
      warn "error: coverage target #{target_name.inspect} was not found. Available targets: #{names}"
      exit 2
    end

    def coverage_file_path(file)
      (file["path"] || file["name"] || "").tr("\\", "/")
    end

	    def critical_path_match?(file, pattern)
	      display_path = coverage_file_path(file)
	      normalized_pattern = pattern.tr("\\", "/")
	      display_path.match?(%r{(?:^|/)#{Regexp.escape(normalized_pattern)}})
	    end

	    def expected_critical_files(repo_root, pattern)
	      normalized_pattern = pattern.tr("\\", "/")
	      absolute_pattern = File.join(repo_root, normalized_pattern)
	      if File.file?(absolute_pattern)
	        return [Pathname.new(absolute_pattern).relative_path_from(Pathname.new(repo_root)).to_s.tr("\\", "/")]
	      end

	      Dir.glob(File.join(absolute_pattern, "**/*.swift")).map do |path|
	        Pathname.new(path).relative_path_from(Pathname.new(repo_root)).to_s.tr("\\", "/")
	      end.sort
	    end

	    files = target.fetch("files", [])
	    patterns.each do |pattern|
	      if repo_root && !repo_root.empty?
	        expected_files = expected_critical_files(repo_root, pattern)
	        expected_files.each do |relative_path|
	          unless files.any? { |file| coverage_file_path(file).end_with?(relative_path) }
	            warn "error: iOS app critical coverage file #{relative_path.inspect} is missing from xccov output"
	            exit 2
          end
        end
      end

      matches = files.select do |file|
        critical_path_match?(file, pattern)
      end

      if matches.empty?
        warn "error: iOS app critical coverage pattern #{pattern.inspect} matched no files"
        exit 2
      end

      matches.each do |file|
        display_path = coverage_file_path(file)
        display_path = "<unknown>" if display_path.empty?
        executable = file.fetch("executableLines", 0).to_i
        covered = file.fetch("coveredLines", 0).to_i
        if executable <= 0
          warn "error: iOS app critical coverage file #{display_path.inspect} has no executable lines"
          exit 2
        end

        percent = (covered.to_f / executable.to_f) * 100.0
        puts format("iOS app critical coverage for %s: %.2f%% (%d/%d), minimum %.2f%%", display_path, percent, covered, executable, minimum)
        if percent + 0.000001 < minimum
          warn format("error: iOS app critical coverage for %s %.2f%% is below minimum %.2f%%", display_path, percent, minimum)
          exit 1
        end
      end
    end
  ' "$report_json" "$target_name" "$minimum_percent" "$critical_patterns" "$repo_root"
}

enforce_ios_package_coverage_threshold() {
  local report_json="$1"
  local minimum_percent="$2"

  ruby -rjson -e '
    report_path, minimum_text = ARGV

    minimum = Float(minimum_text)
    if minimum < 0.0 || minimum > 100.0
      warn "error: coverage minimum must be between 0 and 100, got #{minimum_text}"
      exit 2
    end

	    report = JSON.parse(File.read(report_path))
	    files = report.fetch("data").fetch(0).fetch("files", [])
	    source_files = files.reject do |file|
	      filename = file.fetch("filename", "").tr("\\", "/")
	      filename.match?(%r{(?:^|/)Tests/}) ||
	        filename.match?(%r{(?:^|/)\.build/}) ||
	        filename.match?(%r{(?:^|/)MavioNetworkPackageTests\.derived/})
	    end

	    if source_files.empty?
	      warn "error: iOS package coverage report contained no non-test source files"
	      exit 2
	    end

	    covered = 0
	    count = 0
	    source_files.each do |file|
	      lines = file.fetch("summary").fetch("lines")
	      covered += lines.fetch("covered").to_i
	      count += lines.fetch("count").to_i
	    end

	    if count <= 0
	      warn "error: iOS package coverage report contained no executable non-test source lines"
	      exit 2
	    end

	    percent = (covered.to_f / count.to_f) * 100.0
	    puts format("iOS package source coverage: %.2f%% (%d/%d), minimum %.2f%%", percent, covered, count, minimum)

    if percent + 0.000001 < minimum
      warn format("error: iOS package coverage %.2f%% is below minimum %.2f%%", percent, minimum)
      exit 1
    end
  ' "$report_json" "$minimum_percent"
}

enforce_ios_package_critical_coverage_threshold() {
  local report_json="$1"
  local minimum_percent="$2"
  local critical_patterns="$3"
  local repo_root="${4:-}"

  ruby -rjson -rpathname -e '
    report_path, minimum_text, pattern_text, repo_root = ARGV

    minimum = Float(minimum_text)
    if minimum < 0.0 || minimum > 100.0
      warn "error: iOS package critical coverage minimum must be between 0 and 100, got #{minimum_text}"
      exit 2
    end

    patterns = pattern_text.split(":").map(&:strip).reject(&:empty?)
    if patterns.empty?
      warn "error: at least one iOS package critical coverage pattern is required"
      exit 2
    end

    report = JSON.parse(File.read(report_path))
    files = report.fetch("data").fetch(0).fetch("files", [])

    def coverage_file_path(file)
      (file["filename"] || file["path"] || file["name"] || "").tr("\\", "/")
    end

    def critical_path_match?(file, pattern)
      display_path = coverage_file_path(file)
      normalized_pattern = pattern.tr("\\", "/")
      display_path.match?(%r{(?:^|/)#{Regexp.escape(normalized_pattern)}})
    end

    def expected_critical_files(repo_root, pattern)
      normalized_pattern = pattern.tr("\\", "/")
      absolute_pattern = File.join(repo_root, normalized_pattern)
      if File.file?(absolute_pattern)
        return [Pathname.new(absolute_pattern).relative_path_from(Pathname.new(repo_root)).to_s.tr("\\", "/")]
      end

      Dir.glob(File.join(absolute_pattern, "**/*.swift")).map do |path|
        Pathname.new(path).relative_path_from(Pathname.new(repo_root)).to_s.tr("\\", "/")
      end.sort
    end

    patterns.each do |pattern|
      if repo_root && !repo_root.empty?
        expected_files = expected_critical_files(repo_root, pattern)
        expected_files.each do |relative_path|
          unless files.any? { |file| coverage_file_path(file).end_with?(relative_path) }
            warn "error: iOS package critical coverage file #{relative_path.inspect} is missing from SwiftPM coverage output"
            exit 2
          end
        end
      end

      matches = files.select { |file| critical_path_match?(file, pattern) }
      if matches.empty?
        warn "error: iOS package critical coverage pattern #{pattern.inspect} matched no files"
        exit 2
      end

      matches.each do |file|
        display_path = coverage_file_path(file)
        lines = file.fetch("summary").fetch("lines")
        covered = lines.fetch("covered").to_i
        executable = lines.fetch("count").to_i
        if executable <= 0
          warn "error: iOS package critical coverage file #{display_path.inspect} has no executable lines"
          exit 2
        end

        percent = (covered.to_f / executable.to_f) * 100.0
        puts format("iOS package critical coverage for %s: %.2f%% (%d/%d), minimum %.2f%%", display_path, percent, covered, executable, minimum)
        if percent + 0.000001 < minimum
          warn format("error: iOS package critical coverage for %s %.2f%% is below minimum %.2f%%", display_path, percent, minimum)
          exit 1
        end
      end
    end
  ' "$report_json" "$minimum_percent" "$critical_patterns" "$repo_root"
}

phase_ios_package_coverage() {
  local MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures"
  export MAVIO_NETWORK_CONTRACT_FIXTURES
  local coverage_report_json coverage_summary_json

  cd "$IOS_REPO"
  mkdir -p "$IOS_PACKAGE_ARTIFACT_DIR"
  swift test --package-path Packages/MavioNetwork --enable-code-coverage
  coverage_report_json="$(swift test --package-path Packages/MavioNetwork --show-codecov-path)"
  if [[ ! -s "$coverage_report_json" ]]; then
    printf "error: missing SwiftPM coverage report at %s\n" "$coverage_report_json" >&2
    return 1
  fi

  coverage_summary_json="$IOS_PACKAGE_ARTIFACT_DIR/package-coverage-summary.json"
  cp "$coverage_report_json" "$coverage_summary_json"
  enforce_ios_package_coverage_threshold "$coverage_summary_json" "$IOS_PACKAGE_COVERAGE_MIN_PERCENT"
  enforce_ios_package_critical_coverage_threshold \
    "$coverage_summary_json" \
    "$IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT" \
    "$IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS" \
    "$IOS_REPO"
  find Packages/MavioNetwork/.build -type f \( -name '*.profdata' -o -name '*.json' -o -name '*.txt' \) > "$IOS_PACKAGE_ARTIFACT_DIR/package-coverage-files.txt" || true
}

assert_ios_app_coverage_xctest_executed() {
  local result_bundle="$1"

  xcrun xcresulttool get test-results tests --path "$result_bundle" --compact |
    ruby -rjson -e '
      required_suites = {
        "NetworkWiringTests" => false
      }
      required_tests = {
        "NetworkWiringTests" => {
          "testDefaultAPIClientDependenciesLetCoordinatorOwnLoginReset()" => false,
          "testDefaultAPIClientSessionInvalidationDrivesLoginRequiredState()" => false,
          "testFactoryProducedRefreshClientTerminalFailureMarksLoginRequiredAndCancelsRetiredCaller()" => false,
          "testBeginTransitionRetiresLeaseAndClosesAdmission()" => false,
          "testTransitionLinearizesBeforeConcurrentLeaseFinish()" => false,
          "testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed()" => false,
          "testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed()" => false,
          "testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop()" => false,
          "testLeaseFinishLinearizesBeforeLaterTransition()" => false,
          "testSignOutRetirementPreventsSameSessionRefreshFromRestoringAToken()" => false,
          "testAppAPIClientSignOutSendsRetiredATokenAndPreservesNewerBLogin()" => false,
          "testRetiredRefreshScopeCommitCannotOverwriteNewLogin()" => false,
          "testRetiredRefreshScopeDiscardCannotRemoveCurrentEpochRefresh()" => false,
          "testRetiredRefreshScopeFailureCleanupCannotInvalidateNewLogin()" => false,
          "testCloseRetiresLeasesAndPermanentlyClosesAdmission()" => false,
          "testClosePreventsInFlightTransitionFromReopeningAdmission()" => false,
          "testAppAuthSessionCoordinatorDoesNotReturnStaleTokenWhenLoginRequired()" => false,
          "testUserCoreTerminalSessionClearRequiresLoginUntilNewTokenStored()" => false,
          "testUserCoreLoginRequiredResetRejectsStaleRefreshCommitGeneration()" => false,
          "testAppAPIClientCommitAuthSessionRequiresCurrentSessionGeneration()" => false,
          "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterLoginRequired()" => false,
          "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterNewerLogin()" => false,
          "testAppAdapterRejectsRetiredSameIDAuthorizationForReplacementSession()" => false,
          "testAppAuthSessionCoordinatorCurrentTokenContextCloseRaceDoesNotReturnToken()" => false,
          "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceDoesNotReturnStaleTokenWhenLoginRequired()" => false,
          "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceRefreshesExpiredReplacementToken()" => false,
          "testSetLoginVCEmitsLoginRequiredNotification()" => false,
          "testUserCoreLoginRequiredStateIsDurableAndClearedByTokenUpdate()" => false,
          "testAppSessionViewStateMarksLoginRequiredWhenNotificationArrives()" => false,
          "testAppSessionViewStateReadsDurableLoginRequiredStateForLateObservers()" => false,
          "testAppSessionViewStateDoesNotShowNetworkWiringBeforeDurableLoginStateLoads()" => false,
          "testAppSessionViewStateClearsLoginRequiredWhenTokenIsStored()" => false,
          "testAppSessionViewStateRemovesObserverFromInjectedNotificationCenter()" => false,
          "testContentViewBindsLoginRequiredStateToRenderedBranchContent()" => false,
          "testContentViewBodyUsesSessionStateToSelectRenderedBranch()" => false,
          "testContentViewBranchMappingUsesSessionDisplayState()" => false,
          "testFactoryProducedRefreshClientFailureDoesNotClearNewerLoginGeneration()" => false,
          "testAppAuthSessionCoordinatorTerminalFailurePublishesLoginRequiredAndReplacementLoginClearsIt()" => false,
          "testAppAuthSessionCoordinatorRequiresLoginWhenProtectedCurrentTokenIsMissing()" => false,
          "testAppAuthSessionCoordinatorMissingProtectedTokenReportsLoginRequiredOnce()" => false,
          "testAppAuthSessionCoordinatorMissingProtectedTokenDoesNotClearNewerLogin()" => false,
          "testAppAuthSessionCoordinatorCancellationBeforeMissingProtectedTokenReportDoesNotRequireLogin()" => false,
          "testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure()" => false,
          "testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate()" => false,
          "testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin()" => false,
          "testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin()" => false,
          "testAppAuthSessionCoordinatorRepeatedTerminalRefreshFailureKeepsLoginRequiredGenerationStable()" => false,
          "testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract()" => false,
          "testAppAuthSessionCoordinatorOverlappingRefreshFailureClearHonorsLaterBoundGeneration()" => false,
          "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration()" => false,
          "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureDoesNotLoseInvalidationDuringGenerationCapture()" => false,
          "testAppAuthSessionCoordinatorCloseThenRefreshFailurePreservesCurrentSessionState()" => false,
          "testCloseBeforeSessionRetirementWriteBoundaryPreservesReplacementSession()" => false,
          "testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement()" => false,
          "testPrecancelledAuthSessionCommitRejectsStoreAdmission()" => false,
          "testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit()" => false,
          "testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce()" => false,
          "testCloseBeforeAuthSessionCommitWriteBoundaryRevokesPendingCommit()" => false,
          "testCloseAfterAuthSessionCommitWriteBoundaryPreservesSuccessfulResult()" => false,
          "testAppAuthSessionCoordinatorCloseMakesRefreshFailureHandlingNoOp()" => false,
          "testAppAuthSessionCoordinatorOverlappingRefreshFailuresForSameClearPublishLoginRequiredState()" => false,
          "testAppAuthSessionCoordinatorRefreshFailureThatPreservesNewerTokenKeepsLoginNotRequired()" => false
        }
      }

      walk = lambda do |node, current_suite|
        next_suite = current_suite
        if node["nodeType"] == "Test Suite" && required_suites.key?(node["name"])
          result = node["result"].to_s
          abort "error: iOS coverage XCTest suite #{node["name"]} did not pass: #{result}" unless result == "Passed"
          required_suites[node["name"]] = true
          next_suite = node["name"]
        elsif node["nodeType"] == "Test Case" &&
            current_suite &&
            required_tests.fetch(current_suite, {}).key?(node["name"])
          result = node["result"].to_s
          abort "error: iOS coverage XCTest case #{current_suite}.#{node["name"]} did not pass: #{result}" unless result == "Passed"
          required_tests.fetch(current_suite)[node["name"]] = true
        end
        Array(node["children"]).each { |child| walk.call(child, next_suite) }
      end

      Array(JSON.parse(STDIN.read)["testNodes"]).each { |node| walk.call(node, nil) }
      missing_suites = required_suites.select { |_name, seen| !seen }.keys
      missing_tests = required_tests.flat_map { |suite, tests| tests.select { |_name, seen| !seen }.keys.map { |test| "#{suite}.#{test}" } }
      missing = missing_suites + missing_tests
      abort "error: iOS coverage result bundle did not include required suite(s): #{missing.join(", ")}" unless missing.empty?
    '
}

phase_ios_app_coverage() {
  local destination report_json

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

  assert_ios_app_coverage_xctest_executed "$IOS_APP_RESULT_BUNDLE"

  xcrun xccov view --report "$IOS_APP_RESULT_BUNDLE" >"$ARTIFACT_DIR/ios-xccov-report.txt" 2>"$ARTIFACT_DIR/ios-xccov-report.stderr"

  report_json="$ARTIFACT_DIR/ios-xccov-report.json"
  xcrun xccov view --report --json "$IOS_APP_RESULT_BUNDLE" >"$report_json"
  enforce_ios_app_coverage_threshold "$report_json" "$IOS_APP_COVERAGE_TARGET_NAME" "$IOS_APP_COVERAGE_MIN_PERCENT"
  enforce_ios_app_critical_coverage_threshold "$report_json" "$IOS_APP_COVERAGE_TARGET_NAME" "$IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT" "$IOS_APP_CRITICAL_COVERAGE_PATTERNS" "$IOS_REPO"
}

phase_android_reports() {
  local gradle_status

  if [[ ! -x "$ANDROID_REPO/gradlew" ]]; then
    printf "error: missing Android Gradle wrapper at %s/gradlew. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  require_jdk17

  cd "$ANDROID_REPO"
  validate_android_gradle_wrapper
  set +e
  MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures" \
    MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    run_android_gradle \
      --no-daemon \
      --dependency-verification strict \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-network:check :mavio-network:jacocoTestReport \
      :mavio-app-networking:check :mavio-app-networking:jacocoTestReport
  gradle_status="$?"
  set -e

  mkdir -p "$ANDROID_ARTIFACT_DIR"
  copy_if_exists "$ANDROID_REPO/mavio-network/build/reports/tests/test" "$ANDROID_ARTIFACT_DIR/mavio-network-test-report"
  copy_if_exists "$ANDROID_REPO/mavio-network/build/test-results/test" "$ANDROID_ARTIFACT_DIR/mavio-network-test-results"
  copy_if_exists "$ANDROID_REPO/mavio-network/build/reports/jacoco/test" "$ANDROID_ARTIFACT_DIR/mavio-network-jacoco-report"
  copy_if_exists "$ANDROID_REPO/mavio-app-networking/build/reports/tests/test" "$ANDROID_ARTIFACT_DIR/mavio-app-networking-test-report"
  copy_if_exists "$ANDROID_REPO/mavio-app-networking/build/test-results/test" "$ANDROID_ARTIFACT_DIR/mavio-app-networking-test-results"
  copy_if_exists "$ANDROID_REPO/mavio-app-networking/build/reports/jacoco/test" "$ANDROID_ARTIFACT_DIR/mavio-app-networking-jacoco-report"

  return "$gradle_status"
}

run_main() {
  local status=0

  printf "Network coverage artifact collector\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Logs: %s\n" "$LOG_DIR"
  printf "Artifacts: %s\n" "$ARTIFACT_DIR"

  enforce_strict_network_evidence_preflight

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "error: refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
    return 1
  fi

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
elif [[ "${1:-}" == "__enforce_ios_package_coverage_threshold" ]]; then
  shift
  enforce_ios_package_coverage_threshold "$@"
elif [[ "${1:-}" == "__enforce_ios_package_critical_coverage_threshold" ]]; then
  shift
  enforce_ios_package_critical_coverage_threshold "$@"
elif [[ "${1:-}" == "__enforce_ios_app_coverage_threshold" ]]; then
  shift
  enforce_ios_app_coverage_threshold "$@"
elif [[ "${1:-}" == "__enforce_ios_app_critical_coverage_threshold" ]]; then
  shift
  enforce_ios_app_critical_coverage_threshold "$@"
elif [[ "${1:-}" == "__find_jdk17_home" ]]; then
  shift
  find_jdk17_home "$@"
elif [[ "${1:-}" == "__java_home_from_path" ]]; then
  shift
  java_home_from_path "$@"
else
  run_main
fi
