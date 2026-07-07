#!/usr/bin/env ruby
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

require "yaml"
require "open3"
require "tempfile"

ROOT = File.expand_path("..", __dir__)
ANDROID_REPO = File.expand_path("../mavio_android", ROOT)

def workflow(path)
  YAML.load_file(File.join(ROOT, path))
end

def fetch_path(object, *keys)
  keys.reduce(object) do |current, key|
    current.fetch(key)
  end
end

def assert(condition, message)
  return if condition

  warn "error: #{message}"
  exit 1
end

def script(path)
  File.read(File.join(ROOT, path), encoding: "UTF-8")
end

def workflow_triggers(workflow_config)
  workflow_config["on"] || workflow_config[true] || {}
end

def workflow_runs_on_pull_request?(workflow_config)
  workflow_triggers(workflow_config).key?("pull_request")
end

def workflow_job_names(workflow_config)
  workflow_config.fetch("jobs").values.map { |job| job.fetch("name") }
end

def shell_array_values(body, array_name)
  match = body.match(/^#{Regexp.escape(array_name)}=\(\n(?<body>.*?)^\)$/m)
  assert(match, "missing shell array #{array_name}")
  match[:body].lines.map(&:strip).map do |line|
    quoted = line.match(/\A"(?<value>.*)"\z/)
    quoted[:value] if quoted
  end.compact
end

def assert_pinned_ref_file(path, label)
  ref = script(path)
  assert(ref.match?(/\A[0-9a-fA-F]{40}\n?\z/),
         "#{label} must contain a full 40-character commit SHA and at most one trailing newline")
end

def assert_pinned_ref_resolves_when_repo_exists(path, label, repo_path, repo_label)
  unless git_work_tree?(repo_path)
    return warn "warning: skipping #{label} resolve check because #{repo_label} checkout is missing at #{repo_path}"
  end

  ref = script(path).strip
  _stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    repo_path,
    "cat-file",
    "-e",
    "#{ref}^{commit}"
  )
  assert(status.success?, "#{label} must resolve to a commit in #{repo_label}: #{stderr.strip}")
end

def git_work_tree?(path)
  return false unless Dir.exist?(path)

  _stdout, _stderr, status = Open3.capture3(
    "git",
    "-C",
    path,
    "rev-parse",
    "--is-inside-work-tree"
  )
  status.success?
end

def android_repo_available?
  git_work_tree?(ANDROID_REPO)
end

def untracked_git_files(repo_path, paths)
  return [] unless git_work_tree?(repo_path)

  stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    repo_path,
    "ls-files",
    "--others",
    "--exclude-standard",
    "--",
    *paths
  )
  assert(status.success?, "failed to inspect untracked files in #{repo_path}: #{stderr.strip}")
  stdout.lines.map(&:strip).reject(&:empty?)
end

def assert_no_untracked_git_files(repo_path, label, paths)
  files = untracked_git_files(repo_path, paths)
  return if files.empty?

  warn "error: #{label} has untracked network files that would be absent from a clean CI checkout:"
  files.each { |file| warn "  #{file}" }
  exit 1
end

def skip_android_repo_assertion(name)
  warn "warning: skipping #{name} because mavio_android checkout is missing at #{ANDROID_REPO}"
end

def extract_shell_function(body, name)
  match = body.match(/^#{Regexp.escape(name)}\(\) \{\n.*?^\}/m)
  assert(match, "missing shell function #{name}")
  match[0]
end

def assert_redaction_behavior(path)
  sentinel = "codex-redaction-sentinel-#{Process.pid}"
  base_url_sentinel = "https://codex-redaction-url-sentinel-#{Process.pid}.example.test/private?token=secret"
  file_sentinel = "/tmp/codex-redaction-file-sentinel-#{Process.pid}.txt"
  device_sentinel = "emulator-#{Process.pid}"
  simulator_sentinel = "00000000-0000-0000-0000-#{Process.pid.to_s.rjust(12, "0")[-12, 12]}"
  path_sentinel = "/tmp/codex-redaction-path-sentinel-#{Process.pid}"
  bearer_sentinel = "Bearer codexBearerSecret.#{Process.pid}.token"
  email_sentinel = "mavio-redaction-#{Process.pid}@example.com"
  body = script(path)
  functions = [
    "redact_sensitive_text",
    "redact_stream"
  ].each_with_object([]) do |name, selected|
    selected << extract_shell_function(body, name) if body.include?("#{name}()")
  end

  Tempfile.create(["redaction-validation", ".sh"]) do |file|
    file.write(<<~BASH)
      #!/usr/bin/env bash
      set -euo pipefail
      VERIFICATION_CODE="#{sentinel}"
      BASE_URL="#{base_url_sentinel}"
      VERIFICATION_CODE_FILE="#{file_sentinel}"
      SIMULATOR_VERIFICATION_CODE_FILE="#{file_sentinel}.sim"
      ANDROID_SERIAL="#{device_sentinel}"
      MAVIO_ANDROID_DEVICE_ID="#{device_sentinel}-configured"
      simulator_id="#{simulator_sentinel}"
      PROJECT="#{path_sentinel}/Mavio.xcodeproj"
      repo_root="#{path_sentinel}"
      IOS_REPO="#{path_sentinel}/ios"
      ANDROID_REPO="#{path_sentinel}/android"
      ANDROID_HOME_RESOLVED="#{path_sentinel}/sdk"
      ADB="#{path_sentinel}/sdk/platform-tools/adb"
      EMULATOR="#{path_sentinel}/sdk/emulator/emulator"
      LOG_DIR="#{path_sentinel}/logs"
      #{functions.join("\n\n")}
      printf '%s\\n' 'token=#{sentinel} MAVIO_TEST_VERIFICATION_CODE=#{sentinel} MAVIO_REAL_BACKEND_VERIFICATION_CODE=#{sentinel} mavioVerificationCode=#{sentinel} mavioVerificationCodeFile=#{file_sentinel}.android mavioRealBackendVerificationCodeFile=#{file_sentinel}.real -PmavioVerificationCodeFile=#{file_sentinel}.gradle MAVIO_TEST_VERIFICATION_CODE_FILE=#{file_sentinel} SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE=#{file_sentinel}.sim MAVIO_TEST_BASE_URL=#{base_url_sentinel} MAVIO_REAL_BACKEND_BASE_URL=#{base_url_sentinel} destination id=#{simulator_sentinel} serial #{device_sentinel} path #{path_sentinel}/ios Authorization: #{bearer_sentinel} email=#{email_sentinel}' | redact_stream
    BASH
    file.close

    stdout, stderr, status = Open3.capture3("bash", file.path)
    assert(status.success?, "#{path} redact_stream behavioral probe failed: #{stderr}")
    assert(!stdout.include?(sentinel), "#{path} redact_stream leaked the verification-code sentinel")
    assert(!stdout.include?(base_url_sentinel), "#{path} redact_stream leaked the base-url sentinel")
    assert(!stdout.include?(file_sentinel), "#{path} redact_stream leaked the verification-code file sentinel")
    assert(!stdout.include?(device_sentinel), "#{path} redact_stream leaked the Android device sentinel")
    assert(!stdout.include?(simulator_sentinel), "#{path} redact_stream leaked the simulator sentinel")
    assert(!stdout.include?(path_sentinel), "#{path} redact_stream leaked the path sentinel")
    assert(!stdout.include?(bearer_sentinel), "#{path} redact_stream leaked the bearer-token sentinel")
    assert(!stdout.include?(email_sentinel), "#{path} redact_stream leaked the email sentinel")
    assert(stdout.include?("<redacted>"), "#{path} redact_stream did not emit redacted markers")
    assert(stdout.include?("<redacted-url>"), "#{path} redact_stream did not emit redacted-url markers")
    assert(stdout.include?("<redacted-file>"), "#{path} redact_stream did not emit redacted-file markers")
    assert(stdout.include?("<redacted-device>"), "#{path} redact_stream did not emit redacted-device markers")
    assert(stdout.include?("<redacted-path>"), "#{path} redact_stream did not emit redacted-path markers")
    assert(stdout.include?("<redacted-email>"), "#{path} redact_stream did not emit redacted-email markers")
    assert(!stdout.include?("MAVIO_TEST_VERIFICATION_CODE=#{sentinel}"),
           "#{path} redact_stream leaked MAVIO_TEST_VERIFICATION_CODE assignment")
  end
end

def assert_verification_code_file_reader_behavior(path)
  function = extract_shell_function(script(path), "read_verification_code_file")

  Tempfile.create(["verification-code-good", ".txt"]) do |good|
    Tempfile.create(["verification-code-embedded-newline", ".txt"]) do |embedded_newline|
      Tempfile.create(["verification-code-leading-newline", ".txt"]) do |leading_newline|
        Tempfile.create(["verification-code-crlf", ".txt"]) do |crlf|
          good.write("123456\n")
          good.close
          embedded_newline.write("123456\n789")
          embedded_newline.close
          leading_newline.write("\n123456")
          leading_newline.close
          crlf.write("123456\r\n")
          crlf.close

          Tempfile.create(["verification-code-reader-validation", ".sh"]) do |file|
            file.write(<<~BASH)
              #!/usr/bin/env bash
              set -euo pipefail
              MAX_VERIFICATION_CODE_FILE_BYTES=64
              #{function}

              good="$(read_verification_code_file "$1")"
              [[ "$good" == "123456" ]]

              if read_verification_code_file "$2" >"$5.out" 2>"$5.err"; then
                exit 11
              fi
              if grep -Fq "$2" "$5.err" || grep -Fq "123456" "$5.err" || grep -Fq "789" "$5.err"; then
                exit 12
              fi

              if read_verification_code_file "$3" >"$5.out" 2>"$5.err"; then
                exit 13
              fi
              if grep -Fq "$3" "$5.err" || grep -Fq "123456" "$5.err"; then
                exit 14
              fi

              if read_verification_code_file "$4" >"$5.out" 2>"$5.err"; then
                exit 15
              fi
              if grep -Fq "$4" "$5.err" || grep -Fq "123456" "$5.err"; then
                exit 16
              fi
            BASH
            file.close

            marker = "#{file.path}.marker"
            _stdout, stderr, status = Open3.capture3(
              "bash",
              file.path,
              good.path,
              embedded_newline.path,
              leading_newline.path,
              crlf.path,
              marker
            )
            assert(status.success?, "#{path} verification-code file reader behavioral probe failed: #{stderr}")
          end
        end
      end
    end
  end
end

def assert_timeout_command_redaction_behavior(path)
  sentinel = "codex-timeout-redaction-sentinel-#{Process.pid}"
  base_url_sentinel = "https://codex-timeout-url-sentinel-#{Process.pid}.example.test/private?token=secret"
  file_sentinel = "/tmp/codex-timeout-file-sentinel-#{Process.pid}.txt"
  device_sentinel = "emulator-#{Process.pid}"
  body = script(path)
  functions = [
    "redact_sensitive_text",
    "redact_command_argument",
    "quote_command",
    "redact_stream",
    "cleanup_timeout_temp_files",
    "terminate_timed_out_process",
    "run_with_timeout"
  ].each_with_object([]) do |name, selected|
    selected << extract_shell_function(body, name) if body.include?("#{name}()")
  end

  Tempfile.create(["timeout-redaction-validation", ".sh"]) do |file|
    file.write(<<~BASH)
      #!/usr/bin/env bash
      set -euo pipefail
      VERIFICATION_CODE="#{sentinel}"
      BASE_URL="#{base_url_sentinel}"
      VERIFICATION_CODE_FILE="#{file_sentinel}"
      ANDROID_SERIAL="#{device_sentinel}"
      TERMINATION_GRACE_SECONDS=1
      PHASE_CLEANUP_GRACE_SECONDS=1
      #{functions.join("\n\n")}
      set +e
      run_with_timeout 1 env MAVIO_TEST_VERIFICATION_CODE="#{sentinel}" MAVIO_TEST_VERIFICATION_CODE_FILE="#{file_sentinel}" MAVIO_REAL_BACKEND_VERIFICATION_CODE="#{sentinel}" MAVIO_REAL_BACKEND_BASE_URL="#{base_url_sentinel}" mavioVerificationCodeFile="#{file_sentinel}.android" mavioRealBackendVerificationCodeFile="#{file_sentinel}.real" -PmavioVerificationCodeFile="#{file_sentinel}.gradle" bash -c 'sleep 3' -- "#{device_sentinel}"
      status="$?"
      set -e
      if [[ "$status" -ne 124 ]]; then
        printf 'expected timeout status 124, got %s\\n' "$status" >&2
        exit 1
      fi
    BASH
    file.close

    stdout, stderr, status = Open3.capture3("bash", file.path)
    assert(status.success?, "#{path} timeout redaction probe failed: #{stderr}")
    combined = "#{stdout}\n#{stderr}"
    assert(!combined.include?(sentinel), "#{path} timeout command rendering leaked the verification-code sentinel")
    assert(!combined.include?(base_url_sentinel), "#{path} timeout command rendering leaked the base-url sentinel")
    assert(!combined.include?(file_sentinel), "#{path} timeout command rendering leaked the verification-code file sentinel")
    assert(!combined.include?(device_sentinel), "#{path} timeout command rendering leaked the device sentinel")
    assert(combined.include?("MAVIO_TEST_VERIFICATION_CODE=") && combined.include?("redacted"),
           "#{path} timeout command rendering did not redact MAVIO_TEST_VERIFICATION_CODE")
    assert(combined.include?("MAVIO_TEST_VERIFICATION_CODE_FILE=") && combined.include?("redacted-file"),
           "#{path} timeout command rendering did not redact MAVIO_TEST_VERIFICATION_CODE_FILE")
    assert(combined.include?("MAVIO_REAL_BACKEND_BASE_URL=") && combined.include?("redacted-url"),
           "#{path} timeout command rendering did not redact MAVIO_REAL_BACKEND_BASE_URL")
  end
end

def assert_real_backend_xctest_guard_behavior
  body = script("Scripts/run-real-backend-tests.sh")
  function = extract_shell_function(body, "assert_real_backend_xctest_executed")

  Tempfile.create(["xctest-guard-skipped", ".log"]) do |skipped_log|
    skipped_log.write("RealBackendLifecycleTests testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle skipped\nExecuted 1 test, with 0 failures\n")
    skipped_log.close

    Tempfile.create(["xctest-guard-passed", ".log"]) do |passed_log|
      passed_log.write("RealBackendLifecycleTests testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle passed\n")
      passed_log.close

      Tempfile.create(["xctest-guard-validation", ".sh"]) do |file|
        file.write(<<~BASH)
          #!/usr/bin/env bash
          set -euo pipefail
          #{function}
          if assert_real_backend_xctest_executed "#{skipped_log.path}" >/dev/null 2>&1; then
            printf 'skipped real-backend XCTest log was accepted\\n' >&2
            exit 1
          fi
          assert_real_backend_xctest_executed "#{passed_log.path}"
        BASH
        file.close

        stdout, stderr, status = Open3.capture3("bash", file.path)
        assert(status.success?, "run-real-backend-tests.sh XCTest execution guard probe failed: #{stdout}\n#{stderr}")
      end
    end
  end
end

def assert_junit_execution_guard_behavior
  body = script("Scripts/run-cross-platform-network-tests.sh")
  function = extract_shell_function(body, "assert_junit_test_executed")
  now = Time.now.to_i

  Tempfile.create(["junit-wrong-method", ".xml"]) do |wrong_method|
    wrong_method.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="notTheLifecycleMethod"/></testsuite>')
    wrong_method.close

    Tempfile.create(["junit-skipped", ".xml"]) do |skipped|
      skipped.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"><skipped/></testcase></testsuite>')
      skipped.close

      Tempfile.create(["junit-passed", ".xml"]) do |passed|
        passed.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"/></testsuite>')
        passed.close

        Tempfile.create(["junit-guard-validation", ".sh"]) do |file|
          file.write(<<~BASH)
            #!/usr/bin/env bash
            set -euo pipefail
            #{function}
            if assert_junit_test_executed "#{wrong_method.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
              printf 'wrong JUnit method was accepted\\n' >&2
              exit 1
            fi
            if assert_junit_test_executed "#{skipped.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
              printf 'skipped JUnit testcase was accepted\\n' >&2
              exit 1
            fi
            assert_junit_test_executed "#{passed.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe"
          BASH
          file.close

          stdout, stderr, status = Open3.capture3("bash", file.path)
          assert(status.success?, "run-cross-platform-network-tests.sh JUnit execution guard probe failed: #{stdout}\n#{stderr}")
        end
      end
    end
  end
end

def assert_cross_platform_runner_timeout_shape
  body = script("Scripts/run-cross-platform-network-tests.sh")
  assert(body.include?("PHASE_CLEANUP_GRACE_SECONDS"),
         "run-cross-platform-network-tests.sh must keep a bounded outer phase timeout with cleanup grace")
  assert(body.include?("PHASE_TIMEOUT_MULTIPLIER"),
         "run-cross-platform-network-tests.sh must use an emergency outer timeout multiplier, not only child timeout plus cleanup grace")
  assert(body.include?("timeout_seconds * PHASE_TIMEOUT_MULTIPLIER"),
         "run-cross-platform-network-tests.sh run_phase must calculate emergency timeout from a multiplied child budget")
  assert(body.include?("require_positive_integer \"MAVIO_PHASE_TIMEOUT_MULTIPLIER\""),
         "run-cross-platform-network-tests.sh must reject non-numeric phase timeout overrides")
  assert(body.include?("phase_outer_timeout_seconds \"$phase_function\" \"$timeout_seconds\""),
         "run-cross-platform-network-tests.sh run_phase must delegate outer timeout calculation to phase-specific budgets")
  assert(body.include?("android_instrumentation)") &&
         body.include?("ANDROID_BOOT_TIMEOUT_SECONDS * 2") &&
         body.include?("timeout_seconds * 2") &&
         body.include?("ANDROID_ADB_OPERATION_TIMEOUT_SECONDS * 6") &&
         body.include?("PHASE_CLEANUP_GRACE_SECONDS * 3"),
         "run-cross-platform-network-tests.sh must budget Android instrumentation for boot, install, test, adb cleanup, diagnostics, and cleanup grace")
  assert(body.match?(/collect_android_diagnostics\(\).*?run_with_timeout "\$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS".*?\$ADB" devices -l.*?run_with_timeout "\$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS".*?\$ADB" logcat/m),
         "run-cross-platform-network-tests.sh must bound Android diagnostic adb/logcat collection")
  run_phase = extract_shell_function(body, "run_phase")
  assert(run_phase.include?('run_with_timeout "$outer_timeout_seconds"') &&
         run_phase.include?("env \\") &&
         run_phase.include?('MAVIO_TEST_LOG_DIR="$LOG_DIR"') &&
         run_phase.include?('MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE"') &&
         run_phase.include?('"$BASH" "$SCRIPT_PATH" __run_phase_function'),
         "run-cross-platform-network-tests.sh run_phase must wrap child phases in run_with_timeout")
  assert(body.include?("ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"),
         "run-cross-platform-network-tests.sh must bound Android app-private secret adb operations")
  assert(body.scan('"$ADB" shell run-as com.mavio.androidtest').length == 1,
         "run-cross-platform-network-tests.sh must route app-private run-as operations through the timeout helper")
  assert(body.include?("adb_run_as_with_timeout sh -c 'umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt'"),
         "run-cross-platform-network-tests.sh must write the Android verification code through the timeout helper with restrictive permissions")
end

def assert_timeout_temp_files_cleaned_on_interrupt(path)
  body = script(path)
  run_with_timeout = extract_shell_function(body, "run_with_timeout")
  assert(body.include?("timeout_temp_files=()"),
         "#{path} must track timeout temp files for process-level cleanup")
  assert(body.include?("cleanup_timeout_temp_files"),
         "#{path} must define timeout temp-file cleanup")
  assert(run_with_timeout.include?('timeout_temp_files+=("$stdout_file" "$stderr_file")'),
         "#{path} run_with_timeout must register stdout/stderr temp files before running child commands")
  assert(run_with_timeout.scan('cleanup_timeout_temp_files "$stdout_file" "$stderr_file"').length >= 2,
         "#{path} run_with_timeout must clean stdout/stderr temp files on every return path")
end

def assert_cross_platform_emulator_cleanup_is_bounded
  body = script("Scripts/run-cross-platform-network-tests.sh")
  cleanup = extract_shell_function(body, "cleanup_emulator")
  assert(body.include?("wait_for_emulator_exit()"),
         "run-cross-platform-network-tests.sh must bound waiting for emulator process exit")
  assert(cleanup.include?('"$ADB" emu kill'),
         "run-cross-platform-network-tests.sh cleanup must ask adb to kill the emulator first")
  assert(cleanup.include?('wait_for_emulator_exit "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"'),
         "run-cross-platform-network-tests.sh cleanup must wait a bounded time after adb emu kill")
  assert(cleanup.include?('kill -TERM "$EMULATOR_PID"') && cleanup.include?('kill -KILL "$EMULATOR_PID"'),
         "run-cross-platform-network-tests.sh cleanup must fall back to process TERM/KILL")
end

def assert_cross_platform_release_gate_platform_skips_fail_closed
  path = "Scripts/run-cross-platform-network-tests.sh"
  body = script(path)
  [
    ["MAVIO_SKIP_IOS", "iOS"],
    ["MAVIO_SKIP_ANDROID", "Android"]
  ].each do |env_name, platform|
    assert(body.include?('MAVIO_RELEASE_GATE:-}" == "1"') &&
           body.include?(%("${#{env_name}:-}" == "1")) &&
           body.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and #{env_name}=1"),
           "#{path} must fail closed when release-gate #{platform} phases are skipped")
  end

  [
    ["MAVIO_SKIP_IOS", "MAVIO_SKIP_ANDROID"],
    ["MAVIO_SKIP_ANDROID", "MAVIO_SKIP_IOS"]
  ].each do |skip_env, other_env|
    env = {
      "MAVIO_RELEASE_GATE" => "1",
      "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
      skip_env => "1",
      other_env => "0",
      "MAVIO_SKIP_DEVICE_TESTS" => "0",
      "MAVIO_TEST_VERIFICATION_CODE" => "111111"
    }
    stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, path))
    combined = "#{stdout}\n#{stderr}"
    assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 #{skip_env}=1")
    assert(combined.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and #{skip_env}=1"),
           "#{path} did not report the release-gate #{skip_env} rejection before test phases")
  end

  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
    "MAVIO_SKIP_IOS" => "0",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "1",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111"
  }
  stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, path))
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1")
  assert(combined.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1"),
         "#{path} did not report the release-gate device skip rejection before test phases")
end

def assert_release_gate_runner_requires_explicit_base_url(path)
  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_TEST_BASE_URL",
    "-u", "MAVIO_REAL_BACKEND_BASE_URL",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 without an explicit base URL")
  assert(combined.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "#{path} did not report the release-gate base-url rejection before test phases")
end

def assert_release_gate_runner_rejects_default_verification_code(path)
  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
    "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE" => "1",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_TEST_VERIFICATION_CODE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE",
    "-u", "MAVIO_TEST_VERIFICATION_CODE_FILE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted release-gate default verification code fallback")
  assert(combined.include?("MAVIO_RELEASE_GATE=1 requires an explicit verification code"),
         "#{path} did not report release-gate verification-code rejection before test phases")
end

def assert_real_backend_runner_defaults_to_https(path)
  body = script(path)
  assert(body.include?('DEFAULT_BASE_URL="https://testing.api.mavio.ai:9000"'),
         "#{path} must default real-backend tests to HTTPS")
  assert(!body.include?('DEFAULT_BASE_URL="http://testing.api.mavio.ai:9000"'),
         "#{path} must not default real-backend tests to cleartext HTTP")
end

def assert_real_backend_runner_rejects_cleartext_without_opt_in(path)
  env = {
    "MAVIO_TEST_BASE_URL" => "HTTP://testing.api.mavio.ai:9000",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted a cleartext real-backend base URL without explicit opt-in")
  assert(combined.include?("Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1"),
         "#{path} did not report the cleartext base-url rejection before test phases")
end

def assert_no_fixed_timeout_kill_sleep(path)
  body = script(path)
  function = extract_shell_function(body, "terminate_timed_out_process")
  assert(!function.match?(/^\s*sleep 2\s*$/),
         "#{path} must not use a fixed 2s TERM-to-KILL delay; use a configurable cleanup grace")
end

def assert_termination_grace_validated(path, variable_name)
  body = script(path)
  assert(body.include?("validate_positive_integer"),
         "#{path} must define positive integer validation for timeout knobs")
  assert(body.include?("validate_positive_integer \"#{variable_name}\""),
         "#{path} must validate #{variable_name} before timeout cleanup can use it")
end

def assert_real_backend_cleanup_is_bounded
  body = script("Scripts/run-real-backend-tests.sh")
  cleanup = extract_shell_function(body, "cleanup_simulator_environment")
  assert(cleanup.scan("run_with_timeout \"$DISCOVERY_TIMEOUT\" xcrun simctl spawn").length >= 4,
         "run-real-backend-tests.sh cleanup must bound simulator launchctl cleanup commands with run_with_timeout")
  assert(!body.include?("SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE=\"$VERIFICATION_CODE\""),
         "run-real-backend-tests.sh must not expose the verification code through SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE")
  assert(body.include?("SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE"),
         "run-real-backend-tests.sh must pass only a verification-code file path to the simulator child")
  assert(body.include?("create_simulator_verification_code_file") &&
         body.include?('SIMULATOR_VERIFICATION_CODE_FILE="/tmp/mavio-real-backend-verification-code-$$.txt"') &&
         body.include?("create_simulator_verification_code_file\n") &&
         body.include?('SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE="$SIMULATOR_VERIFICATION_CODE_FILE"'),
         "run-real-backend-tests.sh must create a simulator-side verification-code file for app-hosted XCTest")
  assert(body.include?("SIMULATOR_CREATED_BY_RUNNER=0"),
         "run-real-backend-tests.sh must track whether it created the simulator")
  assert(cleanup.include?('if [[ "$SIMULATOR_CREATED_BY_RUNNER" -eq 1') &&
         cleanup.include?("xcrun simctl shutdown") &&
         cleanup.include?("xcrun simctl delete"),
         "run-real-backend-tests.sh cleanup must shutdown and delete runner-created simulators")
end

def assert_real_backend_parent_secret_cleanup
  runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  real_workflow = script(".github/workflows/network-real-backend.yml")

  [
    "register_ios_simulator_secret_cleanup",
    "register_android_device_secret_cleanup",
    "cleanup_registered_ios_simulator_secrets",
    "cleanup_registered_android_device_secrets",
    "collect_phase_secret_cleanup_markers",
    "redact_phase_secret_cleanup_markers"
  ].each do |function_name|
    assert(runner.include?("#{function_name}()"),
           "run-cross-platform-network-tests.sh must define #{function_name} for parent-owned secret cleanup")
  end

  parent_cleanup = extract_shell_function(runner, "cleanup_cross_platform_environment")
  ios_cleanup = extract_shell_function(runner, "cleanup_registered_ios_simulator_secrets")
  assert(parent_cleanup.include?("cleanup_registered_ios_simulator_secrets") &&
         parent_cleanup.include?("cleanup_registered_android_device_secrets"),
         "run-cross-platform-network-tests.sh parent EXIT cleanup must remove registered simulator/device secret files")
  [
    "MAVIO_RUN_REAL_BACKEND_TESTS",
    "MAVIO_REAL_BACKEND_BASE_URL",
    "MAVIO_REAL_BACKEND_VERIFICATION_CODE",
    "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE",
    "MAVIO_TEST_VERIFICATION_CODE",
    "MAVIO_TEST_VERIFICATION_CODE_FILE"
  ].each do |env_name|
    assert(ios_cleanup.include?(env_name),
           "run-cross-platform-network-tests.sh parent iOS cleanup must unset #{env_name}")
  end
  assert(ios_cleanup.include?("launchctl unsetenv") && ios_cleanup.include?('rm -f "$secret_file"'),
         "run-cross-platform-network-tests.sh parent iOS cleanup must unset simulator env and remove the simulator-side secret file")

  run_phase = extract_shell_function(runner, "run_phase")
  assert(run_phase.include?('collect_phase_secret_cleanup_markers "$log_file"'),
         "run-cross-platform-network-tests.sh run_phase must parse child cleanup markers after each phase")
  assert(run_phase.include?('redact_phase_secret_cleanup_markers "$log_file"'),
         "run-cross-platform-network-tests.sh run_phase must redact child cleanup markers before logs can be tailed or uploaded")
  failed_phase_context = extract_shell_function(runner, "print_failed_phase_context")
  assert(!failed_phase_context.include?('log=\'${phase_logs[$index]}\'') &&
         failed_phase_context.include?('basename "${phase_logs[$index]}"'),
         "run-cross-platform-network-tests.sh failed phase context must print log basenames, not absolute paths")
  failure_attribution = extract_shell_function(runner, "print_failure_attribution")
  assert(failure_attribution.include?('$(basename "$(phase_log "preflight")")'),
         "run-cross-platform-network-tests.sh preflight failure attribution must print log basenames, not absolute paths")

  android_instrumentation = extract_shell_function(runner, "android_instrumentation")
  assert(android_instrumentation.include?("MAVIO_ANDROID_SECRET_CLEANUP"),
         "run-cross-platform-network-tests.sh Android instrumentation phase must emit device cleanup markers for parent cleanup")
  assert(ios_runner.include?("MAVIO_SIMULATOR_SECRET_CLEANUP"),
         "run-real-backend-tests.sh must emit a simulator secret cleanup marker for the simulator-side secret file")
  configuration_index = ios_runner.index('printf "Configuring simulator test environment\n"')
  simulator_marker_index = ios_runner.index('MAVIO_SIMULATOR_SECRET_CLEANUP simulator=%s file=%s', configuration_index)
  simulator_secret_write_index = ios_runner.index('create_simulator_verification_code_file', configuration_index)
  assert(configuration_index && simulator_marker_index && simulator_secret_write_index &&
         simulator_marker_index < simulator_secret_write_index,
         "run-real-backend-tests.sh must register simulator secret cleanup before writing the simulator-side secret file")
  assert(!ios_runner.include?('printf "Simulator ID: %s\n" "$simulator_id"'),
         "run-real-backend-tests.sh must not print raw simulator UDIDs into real-backend logs")
  assert(!ios_runner.include?('printf "Project: %s\n" "$PROJECT"'),
         "run-real-backend-tests.sh must not print raw local project paths into real-backend logs")
  assert(!runner.include?('printf "iOS repo: %s\n" "$IOS_REPO"') &&
         !runner.include?('printf "Android repo: %s\n" "$ANDROID_REPO"') &&
         !runner.include?('printf "Android SDK: %s\n" "$ANDROID_HOME_RESOLVED"') &&
         !runner.include?('printf "Logs: %s\n" "$LOG_DIR"'),
         "run-cross-platform-network-tests.sh must not print raw repo, SDK, or log-directory paths")
  assert(runner.include?('"$ADB" devices -l 2>&1 | redact_stream'),
         "run-cross-platform-network-tests.sh must redact adb devices output before writing CI artifacts")

  assert(!real_workflow.include?("run_device_tests"),
         "network-real-backend.yml release gate must not expose a run_device_tests input")
  assert(!real_workflow.include?("MAVIO_SKIP_DEVICE_TESTS"),
         "network-real-backend.yml release gate must not set MAVIO_SKIP_DEVICE_TESTS")

  assert_parent_secret_cleanup_marker_behavior(runner)
end

def assert_parent_secret_cleanup_marker_behavior(runner)
  functions = [
    "redact_sensitive_text",
    "redact_stream",
    "redact_stream_preserving_secret_cleanup_markers",
    "register_ios_simulator_secret_cleanup",
    "register_android_device_secret_cleanup",
    "collect_phase_secret_cleanup_markers",
    "redact_phase_secret_cleanup_markers",
    "cleanup_registered_ios_simulator_secrets"
  ].map { |function_name| extract_shell_function(runner, function_name) }

  Tempfile.create(["secret-cleanup-markers", ".log"]) do |log|
    log.write(<<~LOG)
      MAVIO_SIMULATOR_SECRET_CLEANUP simulator=SIM-123 file=/tmp/mavio-real-backend-verification-code-1.txt
      MAVIO_SIMULATOR_SECRET_CLEANUP simulator=SIM-123 file=/tmp/mavio-real-backend-verification-code-1.txt
      MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt
      MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt trailing-secret
      non-marker serial emulator-5554
    LOG
    log.close

    Tempfile.create(["secret-cleanup-marker-validation", ".sh"]) do |file|
      body = <<~'BASH'
        #!/usr/bin/env bash
        set -euo pipefail
        registered_ios_simulator_ids=()
        registered_ios_simulator_secret_files=()
        registered_android_device_serials=()
        registered_android_device_secret_files=()
        __FUNCTIONS__
        phase_log="$(mktemp)"
        ANDROID_SERIAL=emulator-5554 redact_stream_preserving_secret_cleanup_markers <"$1" >"$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt' "$phase_log"
        grep -Fq 'non-marker serial <redacted-device>' "$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP serial=<redacted-device> file=<redacted-file> trailing-secret' "$phase_log"
        collect_phase_secret_cleanup_markers "$phase_log"
        redact_phase_secret_cleanup_markers "$phase_log"
        [[ "${#registered_ios_simulator_ids[@]}" -eq 1 ]]
        [[ "${registered_ios_simulator_ids[0]}" == "SIM-123" ]]
        [[ "${registered_ios_simulator_secret_files[0]}" == "/tmp/mavio-real-backend-verification-code-1.txt" ]]
        [[ "${#registered_android_device_serials[@]}" -eq 1 ]]
        [[ "${registered_android_device_serials[0]}" == "emulator-5554" ]]
        [[ "${registered_android_device_secret_files[0]}" == "/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt" ]]
        ! grep -Fq 'SIM-123' "$phase_log"
        ! grep -Fq '/tmp/mavio-real-backend-verification-code-1.txt' "$phase_log"
        ! grep -Fq 'emulator-5554' "$phase_log"
        ! grep -Fq '/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt' "$phase_log"
        grep -Fq 'MAVIO_SIMULATOR_SECRET_CLEANUP registered=true' "$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP registered=true' "$phase_log"
        PHASE_CLEANUP_GRACE_SECONDS=9
        command_log="$(mktemp)"
        run_with_timeout() {
          shift
          printf '%s\n' "$*" >> "$command_log"
        }
        cleanup_registered_ios_simulator_secrets
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_RUN_REAL_BACKEND_TESTS' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_REAL_BACKEND_BASE_URL' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 rm -f /tmp/mavio-real-backend-verification-code-1.txt' "$command_log"
        [[ "${#registered_ios_simulator_ids[@]}" -eq 0 ]]
      BASH
      file.write(body.sub("__FUNCTIONS__", functions.join("\n\n")))
      file.close

      stdout, stderr, status = Open3.capture3("bash", file.path, log.path)
      assert(status.success?, "parent secret cleanup marker behavioral probe failed: #{stdout}\n#{stderr}")
    end
  end
end

def assert_real_backend_secret_file_handoff
  runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_smoke = extract_shell_function(runner, "ios_cli_smoke")
  android_smoke = extract_shell_function(runner, "android_jvm_smoke")
  ios_xctest = extract_shell_function(runner, "ios_app_xctest")
  android_instrumentation = extract_shell_function(runner, "android_instrumentation")
  run_phase = extract_shell_function(runner, "run_phase")
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  ios_tool = script("Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift")
  ios_app_tests = script("MavioTests/RealBackendLifecycleTests.swift")
  android_support = if android_repo_available?
                      File.read(
                        File.join(ANDROID_REPO, "mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt")
                      )
                    end

  assert(runner.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         runner.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh must accept verification-code file aliases")
  assert(runner.include?("MAX_VERIFICATION_CODE_FILE_BYTES=64") &&
         runner.include?("read_verification_code_file") &&
         runner.include?("carriage_return_count") &&
         runner.include?("last_byte") &&
         runner.include?("tail -c 1") &&
         !runner.include?('cat "$MAVIO_TEST_VERIFICATION_CODE_FILE"') &&
         !runner.include?('cat "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"'),
         "run-cross-platform-network-tests.sh must bound verification-code file reads without raw cat and reject CR or embedded LF")
  assert(ios_runner.include?("MAX_VERIFICATION_CODE_FILE_BYTES=64") &&
         ios_runner.include?("read_verification_code_file") &&
         ios_runner.include?("carriage_return_count") &&
         ios_runner.include?("last_byte") &&
         ios_runner.include?("tail -c 1") &&
         !ios_runner.include?('cat "$MAVIO_TEST_VERIFICATION_CODE_FILE"') &&
         !ios_runner.include?('cat "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"'),
         "run-real-backend-tests.sh must bound verification-code file reads without raw cat and reject CR or embedded LF")
  assert_verification_code_file_reader_behavior("Scripts/run-cross-platform-network-tests.sh")
  assert_verification_code_file_reader_behavior("Scripts/run-real-backend-tests.sh")
  assert(runner.include?("chmod 600 \"$VERIFICATION_CODE_FILE\""),
         "run-cross-platform-network-tests.sh must create a 0600 local verification-code file")
  assert(android_instrumentation.include?("chmod 600 \"$local_secret_file\""),
         "run-cross-platform-network-tests.sh Android instrumentation must chmod its local verification-code file")
  assert(android_instrumentation.include?("umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt"),
         "run-cross-platform-network-tests.sh Android instrumentation must write the device verification-code file with umask 077 and chmod 600")
  assert(runner.include?("unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE"),
         "run-cross-platform-network-tests.sh must unset raw verification-code env vars after writing the local secret file")
  assert(runner.include?("unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh must unset inherited verification-code file aliases after writing the local secret file")
  assert(ios_runner.include?("unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE") &&
         ios_runner.include?("unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-real-backend-tests.sh must scrub inherited verification-code env vars after writing its local secret file")
  assert(ios_runner.include?('timeout_temp_files=("$VERIFICATION_CODE_FILE")') &&
         ios_runner.index('timeout_temp_files=("$VERIFICATION_CODE_FILE")') <
           ios_runner.index('printf "%s" "$VERIFICATION_CODE" >"$VERIFICATION_CODE_FILE"'),
         "run-real-backend-tests.sh must register its local verification-code file for cleanup before writing the secret")
  assert(run_phase.include?("-u MAVIO_TEST_VERIFICATION_CODE") &&
         run_phase.include?("-u MAVIO_REAL_BACKEND_VERIFICATION_CODE") &&
         run_phase.include?("-u MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         run_phase.include?("-u MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh run_phase must scrub inherited verification-code env vars from child phases")
  [ios_smoke, android_smoke].each do |function|
    assert(function.include?("MAVIO_TEST_VERIFICATION_CODE_FILE=\"$VERIFICATION_CODE_FILE\""),
           "CLI/JVM smoke phases must receive only MAVIO_TEST_VERIFICATION_CODE_FILE")
  end
  [ios_smoke, android_smoke, ios_xctest, android_instrumentation].each do |function|
    assert(!function.match?(/MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE="\$VERIFICATION_CODE"/),
           "cross-platform child phases must not pass raw verification-code env vars")
    assert(!function.match?(/MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE="\$(?:VERIFICATION_CODE_FILE|local_secret_file|device_secret_file)"/),
           "cross-platform child phases must not pass the real-backend file alias; use MAVIO_TEST_VERIFICATION_CODE_FILE only")
  end
  assert(!ios_runner.match?(/SIMCTL_CHILD_MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE=/),
         "run-real-backend-tests.sh must not expose raw verification code through SIMCTL_CHILD env")
  assert(!ios_runner.match?(/launchctl setenv MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE\b/),
         "run-real-backend-tests.sh must not expose raw verification code through simulator launchctl")
  assert(!ios_runner.match?(/export MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE=/),
         "run-real-backend-tests.sh must not export raw verification-code env vars to xcodebuild")
  assert(ios_tool.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         ios_tool.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "MavioBackendSmoke must support verification-code file env aliases")
  assert(ios_tool.include?('"https://testing.api.mavio.ai:9000"') &&
         !ios_tool.include?('"http://testing.api.mavio.ai:9000"'),
         "MavioBackendSmoke must default to HTTPS real-backend base URL")
  assert(ios_tool.include?("MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND") &&
         ios_tool.include?("Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1"),
         "MavioBackendSmoke must require explicit opt-in for cleartext real-backend base URLs")
  assert(ios_tool.include?("maxVerificationCodeFileBytes") &&
         ios_tool.include?("invalidVerificationCodeFile") &&
         ios_tool.include?("FileHandle(forReadingFrom:") &&
         ios_tool.include?("read(upToCount: Int(maxVerificationCodeFileBytes) + 1)") &&
         !ios_tool.include?("String(contentsOfFile: path") &&
         !ios_tool.include?("String(contentsOf: url"),
         "MavioBackendSmoke must bound verification-code file reads")
  assert(ios_app_tests.include?("maxVerificationCodeFileBytes") &&
         ios_app_tests.include?("invalidVerificationCodeFile") &&
         ios_app_tests.include?("FileHandle(forReadingFrom:") &&
         ios_app_tests.include?("read(upToCount: Int(maxVerificationCodeFileBytes) + 1)") &&
         !ios_app_tests.include?("String(contentsOfFile: path") &&
         !ios_app_tests.include?("String(contentsOf: url"),
         "iOS real-backend XCTest must bound verification-code file reads")
  assert(ios_app_tests.include?("MAVIO_RELEASE_GATE") &&
         ios_app_tests.include?("missingReleaseGateBaseURL") &&
         ios_app_tests.include?("testLoadRequiresExplicitBaseURLInReleaseGateMode") &&
         ios_app_tests.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "iOS real-backend XCTest configuration must fail release-gate mode without an explicit base URL")
  assert(ios_app_tests.include?("missingReleaseGateVerificationCode") &&
         ios_app_tests.include?("testLoadReleaseGateRejectsDefaultVerificationCodeFallback") &&
         ios_app_tests.include?("MAVIO_RELEASE_GATE=1 requires an explicit verification code"),
         "iOS real-backend XCTest configuration must fail release-gate mode with default verification-code fallback")
  if android_support
    assert(android_support.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
           android_support.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
           "Android real-backend support must support verification-code file env aliases")
    assert(android_support.include?("MaxVerificationCodeFileBytes") &&
           android_support.include?("readVerificationCodeFile") &&
           android_support.include?("readNBytes(MaxVerificationCodeFileBytes + 1)") &&
           !android_support.include?("Files.readString(Path.of(path)).trim()") &&
           !android_support.include?("Files.readString(codePath)"),
           "Android real-backend support must bound verification-code file reads")
  else
    skip_android_repo_assertion("Android real-backend support source checks")
  end
end

def assert_android_real_backend_infra
  unless android_repo_available?
    skip_android_repo_assertion("Android real-backend infra source checks")
    return
  end

  support = File.read(
    File.join(ANDROID_REPO, "mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt")
  )
  smoke_test = File.read(
    File.join(ANDROID_REPO, "mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt")
  )
  host_gradle = File.read(
    File.join(ANDROID_REPO, "mavio-android-test-host/build.gradle.kts")
  )
  instrumented_test = File.read(
    File.join(ANDROID_REPO, "mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt")
  )

  assert(support.include?("NonCancellable") && support.include?("withContext(NonCancellable)"),
         "Android real-backend lifecycle cleanup must run under NonCancellable")
  assert(smoke_test.include?("runTest(timeout =") && smoke_test.include?("minutes"),
         "Android JVM real-backend smoke test must use an explicit long runTest timeout")
  assert(instrumented_test.include?("runTest(timeout =") && instrumented_test.include?("minutes"),
         "Android instrumentation real-backend test must use an explicit long runTest timeout")
  assert(host_gradle.include?('environmentValue("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE")') &&
         host_gradle.include?('testInstrumentationRunnerArguments["mavioRealBackendVerificationCodeFile"]'),
         "Android test host must forward MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE to instrumentation")
  assert(instrumented_test.include?('arguments.getString("mavioRealBackendVerificationCodeFile")'),
         "Android instrumentation test must read the real-backend verification-code file alias")
  assert(instrumented_test.include?("RealBackendConfiguration.readVerificationCodeFile") &&
         !instrumented_test.include?("readText()"),
         "Android instrumentation test must use bounded verification-code file reads")
  assert(host_gradle.include?("MAVIO_RELEASE_GATE") &&
         host_gradle.include?("mavioReleaseGate") &&
         host_gradle.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "Android test host must fail release-gate instrumentation config without an explicit base URL")
  assert(instrumented_test.include?("mavioReleaseGate") &&
         instrumented_test.include?('arguments.getString("mavioReleaseGate") != "1"') &&
         instrumented_test.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "Android instrumentation test must not silently default base URL when mavioReleaseGate=1")
end

def assert_real_backend_runner_has_execution_guards
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  cross_platform_runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_xctest = extract_shell_function(cross_platform_runner, "ios_app_xctest")
  android_jvm = extract_shell_function(cross_platform_runner, "android_jvm_smoke")
  android_instrumentation = extract_shell_function(cross_platform_runner, "android_instrumentation")

  assert(ios_runner.include?("assert_real_backend_xctest_executed"),
         "run-real-backend-tests.sh must fail if the real-backend XCTest target is skipped or not executed")
  assert(ios_runner.include?("testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle"),
         "run-real-backend-tests.sh must assert the concrete real-backend XCTest method executed")
  assert(ios_xctest.include?("Scripts/run-real-backend-tests.sh"),
         "run-cross-platform-network-tests.sh iOS app phase must delegate to the guarded iOS runner")
  assert(cross_platform_runner.include?("assert_junit_test_executed"),
         "run-cross-platform-network-tests.sh must validate Android JUnit XML instead of trusting Gradle success alone")
  assert(android_jvm.include?("--rerun-tasks") &&
         android_jvm.include?('rm -rf "$ANDROID_REPO/mavio-network/build/test-results/test"'),
         "Android JVM real-backend smoke phase must avoid stale JUnit XML")
  assert(android_instrumentation.include?("--rerun-tasks") &&
         android_instrumentation.include?('rm -rf "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected"'),
         "Android instrumentation phase must avoid stale JUnit XML")
  assert(android_jvm.include?('assert_junit_test_executed "$ANDROID_REPO/mavio-network/build/test-results/test/TEST-*.xml"') &&
         android_jvm.include?('"real backend disposable account lifecycle"') &&
         android_jvm.include?("com.mavio.network.RealBackendLifecycleSmokeTest"),
         "Android JVM real-backend smoke phase must fail if its target test is skipped or missing")
  assert(android_instrumentation.include?('assert_junit_test_executed "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected/**/*.xml"') &&
         android_instrumentation.include?('"realBackendDisposableAccountLifecycle"') &&
         android_instrumentation.include?("com.mavio.androidtest.RealBackendInstrumentedTest"),
         "Android instrumentation phase must fail if its target test is skipped or missing")
  assert_real_backend_xctest_guard_behavior
  assert_junit_execution_guard_behavior
end

def assert_all_gradle_invocations_are_hardened(path)
  lines = script(path).lines
  lines.each_with_index do |line, index|
    next unless line.include?("./gradlew")
    next if line.include?("printf")

    command = shell_continuation_block_from_lines(lines, index)
    assert(command.include?("--no-daemon"),
           "#{path} Gradle invocation on line #{index + 1} must include --no-daemon")
    assert(command.include?("--dependency-verification strict"),
           "#{path} Gradle invocation on line #{index + 1} must use strict dependency verification")
  end
end

def assert_ios_package_coverage_fails_closed
  body = script("Scripts/run-network-coverage.sh")
  package_phase = extract_shell_function(body, "phase_ios_package_coverage")
  assert(body.include?("MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT"),
         "run-network-coverage.sh must define a SwiftPM package coverage minimum")
  assert(body.include?("enforce_ios_package_coverage_threshold"),
         "run-network-coverage.sh must fail closed on SwiftPM package coverage")
  assert(package_phase.include?("--show-codecov-path") && package_phase.include?("cp \"$coverage_report_json\""),
         "run-network-coverage.sh must use SwiftPM's generated codecov report for package line coverage")
  assert(package_phase.include?("enforce_ios_package_coverage_threshold"),
         "run-network-coverage.sh iOS package coverage phase must enforce its minimum")
end

def assert_real_backend_docs_do_not_inline_verification_code
  body = script("docs/network-real-backend-testing.md")
  assert(!body.match?(/MAVIO_TEST_VERIFICATION_CODE=037941\s+(?:\\\s*)?Scripts\/run-cross-platform-network-tests\.sh/),
         "network-real-backend-testing.md must not show inline verification-code command examples")
  assert(body.include?("read -rsp"),
         "network-real-backend-testing.md must prefer prompt/export examples for verification codes")
end

def assert_current_review_docs_do_not_use_mutable_pin_vars
  [
    "docs/network-review/README.md",
    "docs/network-review/2026-06-28-missing-test-checklist.md",
    "docs/network-review/2026-06-28-three-round-network-review.md"
  ].each do |path|
    body = script(path)
    assert(!body.match?(/\bMAVIO_(?:ANDROID|IOS)_REF\b/),
           "#{path} must describe source-controlled cross-repo pin files, not mutable MAVIO_*_REF variables")
  end
end

def checkout_step(steps, name)
  steps.find { |step| step["name"] == name }
end

def step_index(steps, name)
  steps.index { |step| step["name"] == name }
end

def assert_recursive_checkout(step, message)
  assert(step, message)
  assert(step.dig("with", "submodules") == "recursive",
         "#{message} must fetch submodules recursively")
end

def normalized_run_command(run)
  run.lines
    .map { |line| line.sub(/(?:^|\s)#.*$/, "").strip }
    .reject(&:empty?)
    .join(" ")
    .gsub(/\\\s+/, " ")
end

def assert_required_run_gate(step, workflow_name, step_name, expected_command = nil)
  assert(step, "#{workflow_name} must include #{step_name}")
  assert(step.key?("run"), "#{workflow_name} #{step_name} must be a run step")
  assert(!step.key?("if"), "#{workflow_name} #{step_name} must not be conditionally skipped")
  assert(!step.key?("continue-on-error"), "#{workflow_name} #{step_name} must fail the job on errors")
  return unless expected_command

  command = normalized_run_command(step.fetch("run").to_s)
  assert(command == expected_command,
         "#{workflow_name} #{step_name} must run #{expected_command}, got #{command.inspect}")
end

def job_needs?(job, dependency)
  needs = job.fetch("needs", [])
  needs == dependency || Array(needs).include?(dependency)
end

def shell_continuation_block(body, start_token)
  lines = body.lines
  start_index = lines.index { |line| line.include?(start_token) }
  assert(start_index, "missing shell command #{start_token}")

  shell_continuation_block_from_lines(lines, start_index)
end

def shell_continuation_block_from_lines(lines, start_index)
  block = []
  lines[start_index..].each do |line|
    block << line
    break unless line.rstrip.end_with?("\\")
  end
  block.join
end

def line_index(body, token)
  body.lines.index { |line| line.include?(token) }
end

def assert_android_coverage_runner_invokes_app_gate
  android_phase = extract_shell_function(script("Scripts/run-network-coverage.sh"), "phase_android_reports")
  gradle_invocation = shell_continuation_block(android_phase, "./gradlew")
  set_plus_e_index = line_index(android_phase, "set +e")
  gradle_invocation_index = line_index(android_phase, "./gradlew")
  gradle_status_index = line_index(android_phase, 'gradle_status="$?"')
  set_minus_e_index = line_index(android_phase, "set -e")
  first_artifact_copy_index = line_index(android_phase, "copy_if_exists")
  return_status_index = line_index(android_phase, 'return "$gradle_status"')

  assert(gradle_invocation.include?(":mavio-app-networking:jacocoTestCoverageVerification"),
         "run-network-coverage.sh Android coverage phase must run mavio-app-networking Jacoco coverage verification in its Gradle invocation")
  assert(gradle_invocation.include?("--no-daemon") &&
         gradle_invocation.include?("--dependency-verification strict"),
         "run-network-coverage.sh Android coverage phase Gradle invocation must stay hardened")
  assert(set_plus_e_index && gradle_invocation_index && gradle_status_index &&
         set_minus_e_index && first_artifact_copy_index && return_status_index &&
         set_plus_e_index < gradle_invocation_index &&
         gradle_invocation_index < gradle_status_index &&
         gradle_status_index < first_artifact_copy_index &&
         gradle_status_index < set_minus_e_index &&
         set_minus_e_index < first_artifact_copy_index &&
         first_artifact_copy_index < return_status_index,
         "run-network-coverage.sh Android coverage phase must preserve Gradle failure status after copying artifacts")
end

def collect_workflow_uses(value, refs = [])
  case value
  when Hash
    value.each do |key, nested|
      refs << nested if key == "uses" && nested.is_a?(String)
      collect_workflow_uses(nested, refs)
    end
  when Array
    value.each { |nested| collect_workflow_uses(nested, refs) }
  end
  refs
end

def assert_immutable_action_refs(workflow_config, path)
  collect_workflow_uses(workflow_config).each do |uses|
    next if uses.start_with?("./")

    assert(uses.match?(/@[0-9a-fA-F]{40}\z/),
           "#{path} action ref must be pinned to a full SHA: #{uses}")
  end
end

assert_pinned_ref_file(".github/network-ci/android-ref.txt", ".github/network-ci/android-ref.txt")
assert_pinned_ref_resolves_when_repo_exists(
  ".github/network-ci/android-ref.txt",
  ".github/network-ci/android-ref.txt",
  ANDROID_REPO,
  "mavio_android"
)

unit_workflow_body = script(".github/workflows/network-unit.yml")
real_backend_workflow_body = script(".github/workflows/network-real-backend.yml")
assert(!unit_workflow_body.include?("vars.MAVIO_ANDROID_REF"),
       "network-unit.yml must use .github/network-ci/android-ref.txt instead of mutable vars.MAVIO_ANDROID_REF")
assert(!real_backend_workflow_body.include?("vars.MAVIO_ANDROID_REF"),
       "network-real-backend.yml must use .github/network-ci/android-ref.txt instead of mutable vars.MAVIO_ANDROID_REF")
assert(!unit_workflow_body.include?("tr -d '[:space:]'"),
       "network-unit.yml must not normalize whitespace in the Android ref pin")
assert(!real_backend_workflow_body.include?("tr -d '[:space:]'"),
       "network-real-backend.yml must not normalize whitespace in the Android ref pin")
assert(unit_workflow_body.include?('\A[0-9a-fA-F]{40}\n?\z'),
       "network-unit.yml must validate the Android ref pin as a whole file")
assert(real_backend_workflow_body.include?('\A[0-9a-fA-F]{40}\n?\z'),
       "network-real-backend.yml must validate the Android ref pin as a whole file")
assert_current_review_docs_do_not_use_mutable_pin_vars

unit = workflow(".github/workflows/network-unit.yml")
real_backend = workflow(".github/workflows/network-real-backend.yml")
assert_immutable_action_refs(unit, "network-unit.yml")
assert_immutable_action_refs(real_backend, "network-real-backend.yml")
branch_protection_script = script("Scripts/verify-branch-protection.sh")
required_branch_contexts = shell_array_values(branch_protection_script, "ios_required_contexts") +
  shell_array_values(branch_protection_script, "android_required_contexts")
forbidden_branch_contexts = shell_array_values(branch_protection_script, "ios_forbidden_contexts")
manual_only_contexts = [
  unit,
  real_backend
].reject { |workflow_config| workflow_runs_on_pull_request?(workflow_config) }
  .flat_map { |workflow_config| workflow_job_names(workflow_config) }
assert(
  (required_branch_contexts & manual_only_contexts).empty?,
  "verify-branch-protection.sh must not require workflow_dispatch-only jobs as PR required checks"
)
assert((forbidden_branch_contexts & manual_only_contexts) == manual_only_contexts,
       "verify-branch-protection.sh must forbid workflow_dispatch-only jobs from remote required checks")
assert(branch_protection_script.include?("must not require manual-only check"),
       "verify-branch-protection.sh must fail when remote branch protection requires a manual-only check")
unit_triggers = unit["on"] || unit[true]
unit_pull_request = unit_triggers.fetch("pull_request")
assert(!unit_pull_request.is_a?(Hash) || !unit_pull_request.key?("paths"),
       "network-unit.yml pull_request trigger must not use paths when its jobs are required checks")
ci_config_job = fetch_path(unit, "jobs", "ci-config")
assert(!ci_config_job.key?("needs"),
       "network-unit.yml ci-config job must not depend on platform jobs")
%w[ci-config ios-unit ios-coverage android-unit].each do |job_name|
  job = fetch_path(unit, "jobs", job_name)
  timeout_minutes = job["timeout-minutes"]
  assert(timeout_minutes.is_a?(Integer) && timeout_minutes.positive?,
         "network-unit.yml #{job_name} job must set a positive timeout-minutes")
end
%w[ios-unit ios-coverage android-unit].each do |job_name|
  job = fetch_path(unit, "jobs", job_name)
  assert(job_needs?(job, "ci-config"),
         "network-unit.yml #{job_name} job must depend on ci-config")
end
ci_config_steps = fetch_path(unit, "jobs", "ci-config", "steps")
ci_config_ios_checkout = checkout_step(ci_config_steps, "Checkout iOS repo")
ci_config_android_validation = checkout_step(ci_config_steps, "Read Android ref pin")
ci_config_android_checkout = checkout_step(ci_config_steps, "Checkout Android repo")
ci_config_network_validation = checkout_step(ci_config_steps, "Validate network CI configuration")
ci_config_android_validation_index = step_index(ci_config_steps, "Read Android ref pin")
ci_config_android_checkout_index = step_index(ci_config_steps, "Checkout Android repo")
ci_config_network_validation_index = step_index(ci_config_steps, "Validate network CI configuration")
unit_ios_steps = fetch_path(unit, "jobs", "ios-unit", "steps")
unit_coverage_steps = fetch_path(unit, "jobs", "ios-coverage", "steps")
unit_ios_checkout = unit_ios_steps.find { |step| step["uses"]&.start_with?("actions/checkout@") }
unit_ios_run = checkout_step(unit_ios_steps, "Run iOS network unit tests")
unit_coverage_checkout = unit_coverage_steps.find { |step| step["uses"]&.start_with?("actions/checkout@") }
unit_coverage_run = checkout_step(unit_coverage_steps, "Collect iOS network coverage")
android_steps = fetch_path(unit, "jobs", "android-unit", "steps")
unit_validation = checkout_step(android_steps, "Read Android ref pin")
unit_checkout = checkout_step(android_steps, "Checkout Android repo")
unit_run = checkout_step(android_steps, "Run Android JVM network tests")
unit_wrapper_validation = checkout_step(android_steps, "Validate Android Gradle wrapper")
unit_validation_index = step_index(android_steps, "Read Android ref pin")
unit_checkout_index = step_index(android_steps, "Checkout Android repo")
unit_wrapper_validation_index = step_index(android_steps, "Validate Android Gradle wrapper")
unit_run_index = step_index(android_steps, "Run Android JVM network tests")

assert_recursive_checkout(ci_config_ios_checkout, "network-unit.yml ci-config iOS checkout")
assert(ci_config_ios_checkout.dig("with", "path") == "mavio_ios",
       "network-unit.yml ci-config iOS checkout must use path mavio_ios so Android can be checked out as a sibling")
assert(ci_config_android_validation, "network-unit.yml ci-config must read the source-controlled Android ref pin")
assert(ci_config_android_checkout, "network-unit.yml ci-config must checkout the Android repo before running the validator")
assert(ci_config_android_validation_index && ci_config_android_checkout_index &&
       ci_config_android_validation_index < ci_config_android_checkout_index,
       "network-unit.yml ci-config must read the Android ref pin before checkout")
assert(ci_config_android_checkout_index && ci_config_network_validation_index &&
       ci_config_android_checkout_index < ci_config_network_validation_index,
       "network-unit.yml ci-config must checkout Android before validate-network-ci-config.rb")
assert(ci_config_android_checkout.dig("with", "path") == "mavio_android",
       "network-unit.yml ci-config Android checkout must use path mavio_android")
assert(ci_config_android_validation["id"] == "android_pin",
       "network-unit.yml ci-config Android ref pin step must expose android_pin outputs")
assert(ci_config_android_validation.dig("env", "MAVIO_ANDROID_REPOSITORY") == "${{ vars.MAVIO_ANDROID_REPOSITORY }}",
       "network-unit.yml ci-config must validate MAVIO_ANDROID_REPOSITORY")
assert(ci_config_android_validation.fetch("run").include?(".github/network-ci/android-ref.txt"),
       "network-unit.yml ci-config must read .github/network-ci/android-ref.txt")
assert(ci_config_android_validation.fetch("run").include?("android_ref="),
       "network-unit.yml ci-config must expose android_ref as a step output")
assert(ci_config_android_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-unit.yml ci-config Android checkout must use the source-controlled Android ref pin")
assert(ci_config_android_checkout.dig("with", "submodules") == "recursive",
       "network-unit.yml ci-config Android checkout must fetch submodules recursively")
assert(ci_config_network_validation.dig("working-directory") == "mavio_ios",
       "network-unit.yml ci-config validator must run from mavio_ios")
assert_recursive_checkout(unit_ios_checkout, "network-unit.yml iOS unit checkout")
assert_required_run_gate(
  unit_ios_run,
  "network-unit.yml",
  "Run iOS network unit tests",
  "Scripts/run-network-unit-tests.sh"
)
assert_recursive_checkout(unit_coverage_checkout, "network-unit.yml iOS coverage checkout")
assert_required_run_gate(
  unit_coverage_run,
  "network-unit.yml",
  "Collect iOS network coverage",
  "Scripts/run-network-coverage.sh"
)
assert(unit_validation, "network-unit.yml must read the source-controlled Android ref pin")
assert(android_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-unit.yml must checkout the Android repo exactly once")
assert(unit_validation_index && unit_checkout_index && unit_validation_index < unit_checkout_index,
       "network-unit.yml must read the Android ref pin before checkout")
assert(unit_validation["id"] == "android_pin",
       "network-unit.yml Android ref pin step must expose android_pin outputs")
assert(unit_validation.dig("env", "MAVIO_ANDROID_REPOSITORY") == "${{ vars.MAVIO_ANDROID_REPOSITORY }}",
       "network-unit.yml must validate MAVIO_ANDROID_REPOSITORY")
assert(!unit_validation.fetch("env", {}).key?("MAVIO_ANDROID_REF"),
       "network-unit.yml must not read MAVIO_ANDROID_REF from mutable repository variables")
assert(unit_validation.fetch("run").include?(".github/network-ci/android-ref.txt"),
       "network-unit.yml must read .github/network-ci/android-ref.txt")
assert(unit_validation.fetch("run").include?("android_ref="),
       "network-unit.yml must expose android_ref as a step output")
assert(unit_validation.fetch("run").include?('\A[0-9a-fA-F]{40}\n?\z'),
       "network-unit.yml must validate the Android ref pin as a whole file")
assert(unit_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-unit.yml Android checkout must use the source-controlled Android ref pin")
assert(unit_checkout.dig("with", "submodules") == "recursive",
       "network-unit.yml Android checkout must fetch submodules recursively")
assert(!unit_checkout.key?("if"), "network-unit.yml Android checkout must not be conditionally skipped")
assert_required_run_gate(
  unit_run,
  "network-unit.yml",
  "Run Android JVM network tests",
  "Scripts/run-network-unit-tests.sh"
)
assert(unit_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-unit.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")
assert(unit_wrapper_validation, "network-unit.yml must validate Android Gradle wrapper before running Gradle")
assert(unit_wrapper_validation_index && unit_run_index && unit_wrapper_validation_index < unit_run_index,
       "network-unit.yml must validate Android Gradle wrapper before Android Gradle tests")
assert(unit_wrapper_validation.fetch("run").include?("Scripts/validate-gradle-wrapper.sh"),
       "network-unit.yml Android wrapper validation must run Scripts/validate-gradle-wrapper.sh")

real_steps = fetch_path(real_backend, "jobs", "real-backend", "steps")
real_ios_checkout = checkout_step(real_steps, "Checkout iOS repo")
real_validation = checkout_step(real_steps, "Read Android ref pin")
real_checkout = checkout_step(real_steps, "Checkout Android repo")
real_run = checkout_step(real_steps, "Run synchronized real backend tests")
real_wrapper_validation = checkout_step(real_steps, "Validate Android Gradle wrapper")
real_network_ci_validation = checkout_step(real_steps, "Validate network CI configuration")
real_avd_provisioning = checkout_step(real_steps, "Provision Android AVD")
real_validation_index = step_index(real_steps, "Read Android ref pin")
real_checkout_index = step_index(real_steps, "Checkout Android repo")
real_wrapper_validation_index = step_index(real_steps, "Validate Android Gradle wrapper")
real_network_ci_validation_index = step_index(real_steps, "Validate network CI configuration")
real_avd_provisioning_index = step_index(real_steps, "Provision Android AVD")
real_run_index = step_index(real_steps, "Run synchronized real backend tests")
real_triggers = real_backend["on"] || real_backend[true]
real_skip_device_tests = real_run.dig("env", "MAVIO_SKIP_DEVICE_TESTS")
real_inputs = real_triggers.fetch("workflow_dispatch").fetch("inputs", {})

assert_recursive_checkout(real_ios_checkout, "network-real-backend.yml iOS checkout")
assert(!real_inputs.key?("run_device_tests"),
       "network-real-backend.yml release gate must not expose a run_device_tests input")
assert(!real_inputs.key?("base_url"),
       "network-real-backend.yml must not expose base_url as workflow_dispatch input")
assert(real_skip_device_tests.nil?,
       "network-real-backend.yml release gate must not set MAVIO_SKIP_DEVICE_TESTS")
assert(real_run.dig("env", "MAVIO_TEST_BASE_URL") == "${{ secrets.MAVIO_TEST_BASE_URL || vars.MAVIO_TEST_BASE_URL }}",
       "network-real-backend.yml must read the real-backend base URL from secret/variable instead of workflow input")
assert(real_validation, "network-real-backend.yml must read the source-controlled Android ref pin")
assert(real_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-real-backend.yml must checkout the Android repo exactly once")
assert(real_validation_index && real_checkout_index && real_validation_index < real_checkout_index,
       "network-real-backend.yml must read the Android ref pin before checkout")
assert(real_validation["id"] == "android_pin",
       "network-real-backend.yml Android ref pin step must expose android_pin outputs")
assert(real_validation.dig("env", "MAVIO_ANDROID_REPOSITORY") == "${{ vars.MAVIO_ANDROID_REPOSITORY }}",
       "network-real-backend.yml must validate MAVIO_ANDROID_REPOSITORY")
assert(!real_validation.fetch("env", {}).key?("MAVIO_ANDROID_REF"),
       "network-real-backend.yml must not read MAVIO_ANDROID_REF from mutable repository variables")
assert(real_validation.fetch("run").include?(".github/network-ci/android-ref.txt"),
       "network-real-backend.yml must read .github/network-ci/android-ref.txt")
assert(real_validation.fetch("run").include?("android_ref="),
       "network-real-backend.yml must expose android_ref as a step output")
assert(real_validation.fetch("run").include?('\A[0-9a-fA-F]{40}\n?\z'),
       "network-real-backend.yml must validate the Android ref pin as a whole file")
assert(!real_checkout.key?("if"), "network-real-backend.yml Android checkout must not be conditionally skipped")
assert(real_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-real-backend.yml Android checkout must use the source-controlled Android ref pin")
assert(real_checkout.dig("with", "submodules") == "recursive",
       "network-real-backend.yml Android checkout must fetch submodules recursively")
assert_required_run_gate(
  real_run,
  "network-real-backend.yml",
  "Run synchronized real backend tests",
  "Scripts/run-cross-platform-network-tests.sh"
)
assert(real_run.dig("env", "MAVIO_SKIP_ANDROID") == "0",
       "network-real-backend.yml must not skip Android when required Android CI config is missing")
assert(real_run.dig("env", "MAVIO_RELEASE_GATE") == "1",
       "network-real-backend.yml must run synchronized tests in release-gate mode")
assert(real_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-real-backend.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")
assert(real_wrapper_validation, "network-real-backend.yml must validate Android Gradle wrapper before running Gradle")
assert(real_wrapper_validation_index && real_run_index && real_wrapper_validation_index < real_run_index,
       "network-real-backend.yml must validate Android Gradle wrapper before real backend tests")
assert(real_wrapper_validation.fetch("run").include?("Scripts/validate-gradle-wrapper.sh"),
       "network-real-backend.yml Android wrapper validation must run Scripts/validate-gradle-wrapper.sh")
assert(real_network_ci_validation, "network-real-backend.yml must run the network CI configuration validator")
assert(real_network_ci_validation.dig("working-directory") == "mavio_ios",
       "network-real-backend.yml network CI validator must run from mavio_ios")
assert(real_network_ci_validation.fetch("run").include?("ruby Scripts/validate-network-ci-config.rb"),
       "network-real-backend.yml network CI validator must run Scripts/validate-network-ci-config.rb")
assert(real_network_ci_validation_index && real_run_index && real_network_ci_validation_index < real_run_index,
       "network-real-backend.yml network CI validator must run before synchronized tests")
assert(real_avd_provisioning, "network-real-backend.yml must provision the default Android AVD before synchronized tests")
assert(real_avd_provisioning_index && real_run_index && real_avd_provisioning_index < real_run_index,
       "network-real-backend.yml Android AVD provisioning must run before synchronized tests")
real_avd_run = real_avd_provisioning.fetch("run")
assert(real_avd_run.include?("sdkmanager") &&
       real_avd_run.include?("system-images;android-${android_api_level};${android_image_channel};${android_abi}") &&
       real_avd_run.include?("arm64-v8a") &&
       real_avd_run.include?("x86_64"),
       "network-real-backend.yml Android AVD provisioning must install the expected Android system image for the runner architecture")
assert(real_avd_provisioning.dig("env", "MAVIO_ANDROID_AVD_NAME") == "MavioNetworkApiTest" &&
       real_avd_run.include?("avdmanager create avd") &&
       real_avd_run.include?('emulator -list-avds | grep -qx "$MAVIO_ANDROID_AVD_NAME"') &&
       real_avd_run.include?('--name "$MAVIO_ANDROID_AVD_NAME"'),
       "network-real-backend.yml Android AVD provisioning must create the default MavioNetworkApiTest AVD")

["Scripts/run-real-backend-tests.sh", "Scripts/run-cross-platform-network-tests.sh"].each do |path|
  body = script(path)
  assert(body.include?("redact_stream"),
         "#{path} must define a stream redaction helper for secret-bearing command output")
  assert(body.scan("redact_stream <").length >= 2,
         "#{path} must pipe captured timeout/stdout/stderr output through redact_stream")
  assert(!body.include?('VERIFICATION_CODE="$VERIFICATION_CODE" perl'),
         "#{path} must not pass the raw verification code to a child perl process through env")
  assert(!body.include?('printf "Verification code: %s\\n" "$VERIFICATION_CODE"'),
         "#{path} must not print the raw real-backend verification code")
  assert(!body.include?('printf "Base URL: %s\\n" "$BASE_URL"'),
         "#{path} must not print the raw real-backend base URL")
  assert(!body.include?('failed against %s\\n" "$BASE_URL"'),
         "#{path} must not print the raw real-backend base URL in failure attribution")
  assert(body.include?("MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"),
         "#{path} must require explicit opt-in for the local default verification code")
  assert_redaction_behavior(path)
  assert_timeout_command_redaction_behavior(path)
  assert_timeout_temp_files_cleaned_on_interrupt(path)
end

["Scripts/run-cross-platform-network-tests.sh", "Scripts/run-network-unit-tests.sh", "Scripts/run-network-coverage.sh"].each do |path|
  assert_all_gradle_invocations_are_hardened(path)
end

unit_runner = script("Scripts/run-network-unit-tests.sh")
assert(unit_runner.include?("phase_ios_backend_smoke_tool_tests"),
       "run-network-unit-tests.sh must define an iOS backend smoke tool test phase")
assert(unit_runner.include?('run_phase "iOS backend smoke tool tests" phase_ios_backend_smoke_tool_tests'),
       "run-network-unit-tests.sh must run iOS backend smoke tool tests in the iOS unit gate")
assert(unit_runner.include?('skip_phase "iOS backend smoke tool tests" "MAVIO_SKIP_IOS=1"'),
       "run-network-unit-tests.sh must explicitly skip backend smoke tool tests only when iOS is skipped")
assert(unit_runner.include?("-only-testing:MavioTests/RealBackendConfigurationTests"),
       "run-network-unit-tests.sh iOS app network wiring phase must include RealBackendConfigurationTests")
assert(unit_runner.include?(":mavio-app-networking:check"),
       "run-network-unit-tests.sh Android phase must run mavio-app-networking check so Jacoco coverage verification is part of the unit gate")
assert(!unit_runner.include?(":mavio-app-networking:test"),
       "run-network-unit-tests.sh Android phase must not bypass mavio-app-networking check with test-only execution")

assert_cross_platform_runner_timeout_shape
[
  "Scripts/run-cross-platform-network-tests.sh",
  "Scripts/run-real-backend-tests.sh",
  "Scripts/run-network-unit-tests.sh",
  "Scripts/run-network-coverage.sh"
].each do |path|
  assert_no_fixed_timeout_kill_sleep(path)
end
assert_termination_grace_validated("Scripts/run-real-backend-tests.sh", "MAVIO_REAL_BACKEND_TERMINATION_GRACE_SECONDS")
assert_termination_grace_validated("Scripts/run-network-unit-tests.sh", "MAVIO_TEST_TERMINATION_GRACE_SECONDS")
assert_termination_grace_validated("Scripts/run-network-coverage.sh", "MAVIO_COVERAGE_TERMINATION_GRACE_SECONDS")

[
  "Scripts/run-cross-platform-network-tests.sh",
  "Scripts/run-network-unit-tests.sh",
  "Scripts/run-network-coverage.sh"
].each do |path|
  body = script(path)
  assert(body.include?('MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1"') &&
         body.include?("refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1"),
         "#{path} must fail instead of passing when every platform phase is skipped")
end
cross_platform_runner = script("Scripts/run-cross-platform-network-tests.sh")
assert(cross_platform_runner.include?('MAVIO_RELEASE_GATE:-}" == "1" && "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1"') &&
       cross_platform_runner.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1"),
       "run-cross-platform-network-tests.sh must fail instead of passing when release-gate device phases are skipped")
assert_release_gate_runner_requires_explicit_base_url("Scripts/run-cross-platform-network-tests.sh")
assert_release_gate_runner_requires_explicit_base_url("Scripts/run-real-backend-tests.sh")
assert_release_gate_runner_rejects_default_verification_code("Scripts/run-cross-platform-network-tests.sh")
assert_release_gate_runner_rejects_default_verification_code("Scripts/run-real-backend-tests.sh")
assert_real_backend_runner_defaults_to_https("Scripts/run-cross-platform-network-tests.sh")
assert_real_backend_runner_defaults_to_https("Scripts/run-real-backend-tests.sh")
assert_real_backend_runner_rejects_cleartext_without_opt_in("Scripts/run-cross-platform-network-tests.sh")
assert_real_backend_runner_rejects_cleartext_without_opt_in("Scripts/run-real-backend-tests.sh")
assert_ios_package_coverage_fails_closed
assert_android_coverage_runner_invokes_app_gate
assert_real_backend_cleanup_is_bounded
assert_real_backend_parent_secret_cleanup
assert_real_backend_secret_file_handoff
assert_cross_platform_release_gate_platform_skips_fail_closed
assert_cross_platform_emulator_cleanup_is_bounded
assert_android_real_backend_infra
assert_real_backend_runner_has_execution_guards
assert_real_backend_docs_do_not_inline_verification_code
assert_no_untracked_git_files(
  ROOT,
  "iOS root",
  [
    ".github",
    "Mavio/Networking",
    "Mavio/Domain/UserCore.swift",
    "MavioTests",
    "NetworkContractFixtures",
    "NetworkContractFixtures.sha256",
    "Scripts"
  ]
)
assert_no_untracked_git_files(
  File.join(ROOT, "Packages/MavioNetwork"),
  "iOS MavioNetwork package",
  [
    "Sources/MavioNetwork",
    "Tests/MavioNetworkTests"
  ]
)

puts "network CI configuration ok"
