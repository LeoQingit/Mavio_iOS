#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "shellwords"
require "tmpdir"

class RunAppUISmokeTests < Minitest::Test
  RUNNER = ENV.fetch("MAVIO_APP_UI_SMOKE_RUNNER", File.expand_path("run-app-ui-smoke.sh", __dir__))
  IDENTIFIERS = [
    "MavioInteractionUITests/LoggedOutLaunchTests/testLoggedOutLaunchRemainsStableAfterRelaunch()",
    "MavioInteractionUITests/AuthenticationSmokeTests/testFixedLocalAccountLogsInAndReachesHome()",
    "MavioInteractionUITests/RegistrationResetSmokeTests/testRegistersLogsOutResetsPasswordAndLogsIn()",
  ].freeze

  def setup
    @root = Dir.mktmpdir("mavio-app-ui-smoke-runner-probe")
    @fake_bin = File.join(@root, "bin")
    @invocations = File.join(@root, "invocations.log")
    @discovery = File.join(@root, "discovery.json")
    @results = File.join(@root, "results.json")
    @devices = File.join(@root, "devices.json")
    @leader_pid_file = File.join(@root, "timeout-leader.pid")
    @child_pid_file = File.join(@root, "timeout-child.pid")
    FileUtils.mkdir_p(@fake_bin)
    File.write(@discovery, xcode_discovery(IDENTIFIERS))
    File.write(@results, xcode_results(IDENTIFIERS.map { |identifier| [identifier, "Passed"] }))
    File.write(@devices, simulator_devices)
    write_fake_xcrun
    write_fake_xcodebuild
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_success_runs_full_target_once_and_preserves_evidence
    output = File.join(@root, "success")
    stdout, stderr, status = run_runner(
      output,
      "MAVIO_REAL_BACKEND_VERIFICATION_CODE" => "must-not-reach-xcodebuild",
      "SIMCTL_CHILD_MAVIO_TEST_BASE_URL" => "https://must-not-reach.invalid",
      "FAKE_REQUIRE_CLEAN_ENV" => "1"
    )

    runner_log = File.file?(File.join(output, "runner.log")) ? File.read(File.join(output, "runner.log")) : ""
    invocations = File.file?(@invocations) ? File.read(@invocations) : ""
    assert status.success?, "#{stdout}\n#{stderr}\n#{runner_log}\n#{invocations}"
    assert_equal "passed\n", classification(output)
    assert_equal(
      {
        "schemaVersion" => 1,
        "status" => "PASS",
        "classification" => "passed",
        "discovered" => 3,
        "executed" => 3,
        "passed" => 3,
        "skipped" => 0,
        "failed" => 0,
        "unknown" => 0,
      },
      JSON.parse(File.read(File.join(output, "gate-summary.json")))
    )

    %w[
      runner.log
      environment/xcode-version.txt
      environment/simctl-devices.json
      environment/simulator.json
      test/discovery.json
      test/discovery.log
      test/xcodebuild.log
      test/MavioInteractionUITests.xcresult/Info.plist
      test/results.json
      test/results-export.log
      test/summary.json
      test/verification.log
      test/attachments/manifest.json
      test/attachments-export.log
    ].each do |relative_path|
      assert File.exist?(File.join(output, relative_path)), "missing #{relative_path}"
    end

    invocations = File.readlines(@invocations, chomp: true)
    assert invocations.any? { |line| line.start_with?("xcrun simctl list -j devices available") }
    assert invocations.any? { |line| line.start_with?("xcrun simctl create ") }
    assert invocations.any? { |line| line == "xcrun simctl boot SIM-CREATED" }
    assert invocations.any? { |line| line == "xcrun simctl bootstatus SIM-CREATED -b" }
    assert invocations.any? { |line| line == "xcrun simctl shutdown SIM-CREATED" }
    assert invocations.any? { |line| line == "xcrun simctl delete SIM-CREATED" }
    assert invocations.any? { |line| line.start_with?("xcrun xcresulttool export attachments ") }

    xcode_commands = invocations.grep(/\Axcodebuild /)
    discovery_command = xcode_commands.find { |line| line.include?("-enumerate-tests") }
    execution_command = xcode_commands.find { |line| line.include?("-resultBundlePath") }
    refute_nil discovery_command
    refute_nil execution_command
    [discovery_command, execution_command].each do |command|
      tokens = Shellwords.split(command)
      assert_equal(
        ["-only-testing:MavioInteractionUITests"],
        tokens.grep(/\A-only-testing:/)
      )
      assert_empty tokens.grep(/\A-skip-testing:/)
    end
    assert_includes execution_command, "-parallel-testing-enabled NO"
    refute_includes execution_command, "-test-iterations"
    refute_includes execution_command, "-retry-tests-on-failure"
    refute_includes execution_command, "-run-tests-until-failure"
    refute_includes execution_command, "CODE_SIGNING_ALLOWED=NO"
  end

  def test_existing_output_directory_is_rejected_before_tools_run
    output = File.join(@root, "existing")
    FileUtils.mkdir_p(output)

    _stdout, stderr, status = run_runner(output)

    refute status.success?
    assert_includes stderr, "output directory already exists"
    refute File.exist?(@invocations)
  end

  def test_missing_nested_output_parent_is_created
    output = File.join(@root, "artifacts", "app-ui-smoke")
    refute File.exist?(File.dirname(output))

    stdout, stderr, status = run_runner(output)

    assert status.success?, "#{stdout}\n#{stderr}"
    assert File.directory?(output)
    assert_equal "passed\n", classification(output)
    assert File.file?(File.join(output, "gate-summary.json"))
    assert_cleanup_invoked
  end

  def test_simulator_discovery_failure_is_classified
    output = File.join(@root, "simulator-discovery-failure")

    _stdout, _stderr, status = run_runner(output, "FAKE_FAIL_SIMULATOR_LIST" => "1")

    refute status.success?
    assert_equal "simulator-discovery-failed\n", classification(output)
    refute File.read(@invocations).include?("simctl create")
  end

  def test_simulator_boot_failure_deletes_created_simulator
    output = File.join(@root, "simulator-boot-failure")

    _stdout, _stderr, status = run_runner(output, "FAKE_FAIL_SIMULATOR_BOOT" => "1")

    refute status.success?
    assert_equal "simulator-boot-failed\n", classification(output)
    invocations = File.read(@invocations)
    assert_includes invocations, "xcrun simctl create"
    assert_includes invocations, "xcrun simctl shutdown SIM-CREATED"
    assert_includes invocations, "xcrun simctl delete SIM-CREATED"
  end

  def test_xcodebuild_discovery_failure_is_classified_and_cleans_up
    output = File.join(@root, "xcode-discovery-failure")

    _stdout, _stderr, status = run_runner(output, "FAKE_FAIL_XCODE_DISCOVERY" => "1")

    refute status.success?
    assert_equal "test-discovery-failed\n", classification(output)
    assert_cleanup_invoked
  end

  def test_xcodebuild_test_failure_preserves_result_evidence_and_cleans_up
    output = File.join(@root, "xcode-test-failure")

    _stdout, _stderr, status = run_runner(output, "FAKE_FAIL_XCODE_TEST" => "1")

    refute status.success?
    assert_equal "test-execution-failed\n", classification(output)
    assert File.exist?(File.join(output, "test/results.json"))
    assert File.exist?(File.join(output, "test/attachments/manifest.json"))
    assert_cleanup_invoked
  end

  def test_verifier_failure_is_classified_and_does_not_write_test_summary
    output = File.join(@root, "verifier-failure")
    incomplete_results = File.join(@root, "incomplete-results.json")
    File.write(
      incomplete_results,
      xcode_results(IDENTIFIERS.drop(1).map { |identifier| [identifier, "Passed"] })
    )

    _stdout, _stderr, status = run_runner(
      output,
      "FAKE_XCODE_RESULTS_FILE" => incomplete_results
    )

    refute status.success?
    assert_equal "evidence-verification-failed\n", classification(output)
    refute File.exist?(File.join(output, "test/summary.json"))
    assert_cleanup_invoked
  end

  def test_phase_timeout_kills_term_ignoring_group_and_cleans_simulator
    output = File.join(@root, "phase-timeout")
    _stdout, _stderr, status = run_runner(
      output,
      "FAKE_HANG_XCODE_TEST" => "1",
      "FAKE_TIMEOUT_LEADER_PID_FILE" => @leader_pid_file,
      "FAKE_TIMEOUT_CHILD_PID_FILE" => @child_pid_file,
      "MAVIO_APP_UI_SMOKE_TEST_TIMEOUT_SECONDS" => "6",
      "MAVIO_APP_UI_SMOKE_TERMINATION_GRACE_SECONDS" => "1"
    )

    refute status.success?
    assert_equal "test-execution-failed\n", classification(output)
    assert File.file?(@leader_pid_file)
    assert File.file?(@child_pid_file)
    leader_pid = Integer(File.read(@leader_pid_file))
    child_pid = Integer(File.read(@child_pid_file))
    refute process_alive?(leader_pid), "timeout left leader #{leader_pid} running"
    refute process_alive?(child_pid), "timeout left child #{child_pid} running"
    assert_cleanup_invoked
  ensure
    Process.kill("KILL", leader_pid) if leader_pid && process_alive?(leader_pid)
    Process.kill("KILL", child_pid) if child_pid && process_alive?(child_pid)
  end

  private

  def run_runner(output, overrides = {})
    environment = {
      "PATH" => "#{@fake_bin}:#{ENV.fetch("PATH")}",
      "FAKE_INVOCATION_LOG" => @invocations,
      "FAKE_XCODE_DISCOVERY_FILE" => @discovery,
      "FAKE_XCODE_RESULTS_FILE" => @results,
      "FAKE_SIMULATOR_DEVICES_FILE" => @devices,
    }.merge(overrides)
    Open3.capture3(environment, "/bin/bash", RUNNER, "--output-dir", output)
  end

  def assert_cleanup_invoked
    invocations = File.read(@invocations)
    assert_includes invocations, "xcrun simctl shutdown SIM-CREATED"
    assert_includes invocations, "xcrun simctl delete SIM-CREATED"
  end

  def classification(output)
    path = File.join(output, "classification.txt")
    assert File.exist?(path), "missing classification.txt"
    File.read(path)
  end

  def process_alive?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  end

  def simulator_devices
    JSON.generate(
      "devices" => {
        "com.apple.CoreSimulator.SimRuntime.iOS-26-5" => [
          {
            "udid" => "EXISTING-PROTOTYPE",
            "name" => "iPhone 17",
            "state" => "Shutdown",
            "isAvailable" => true,
            "deviceTypeIdentifier" => "com.apple.CoreSimulator.SimDeviceType.iPhone-17",
          },
        ],
      }
    )
  end

  def xcode_discovery(identifiers)
    JSON.generate(
      "values" => [
        {
          "enabledTests" => identifiers.map { |identifier| { "identifier" => identifier } },
          "disabledTests" => [],
        },
      ]
    )
  end

  def xcode_results(test_cases)
    JSON.generate(
      "testNodes" => [
        {
          "nodeType" => "UI test bundle",
          "name" => "MavioInteractionUITests",
          "children" => test_cases.group_by { |identifier, _result| identifier.split("/", 3)[1] }.map do |suite, cases|
            {
              "nodeType" => "Test Suite",
              "name" => suite,
              "children" => cases.map do |identifier, result|
                {
                  "nodeType" => "Test Case",
                  "name" => identifier.split("/", 3)[2],
                  "result" => result,
                }
              end,
            }
          end,
        },
      ]
    )
  end

  def write_executable(name, contents)
    path = File.join(@fake_bin, name)
    File.write(path, contents)
    FileUtils.chmod(0o755, path)
  end

  def write_fake_xcrun
    write_executable("xcrun", <<~'BASH')
      #!/bin/bash
      printf 'xcrun %s\n' "$*" >>"$FAKE_INVOCATION_LOG"
      if [[ "$1 $2 $3" == "--sdk macosx --show-sdk-path" ]]; then
        printf '/\n'
      elif [[ "$1 $2 $3 $4 $5" == "simctl list -j devices available" ]]; then
        [[ "${FAKE_FAIL_SIMULATOR_LIST:-}" == "1" ]] && exit 7
        cat "$FAKE_SIMULATOR_DEVICES_FILE"
      elif [[ "$1 $2" == "simctl create" ]]; then
        printf 'SIM-CREATED\n'
      elif [[ "$1 $2" == "simctl boot" ]]; then
        [[ "${FAKE_FAIL_SIMULATOR_BOOT:-}" == "1" ]] && exit 8
        exit 0
      elif [[ "$1 $2" == "simctl bootstatus" ]]; then
        exit 0
      elif [[ "$1 $2 $3" == "simctl spawn SIM-CREATED" ]]; then
        exit 0
      elif [[ "$1 $2" == "simctl shutdown" || "$1 $2" == "simctl delete" ]]; then
        exit 0
      elif [[ "$1 $2 $3 $4" == "xcresulttool get test-results tests" ]]; then
        cat "$FAKE_XCODE_RESULTS_FILE"
      elif [[ "$1 $2 $3" == "xcresulttool export attachments" ]]; then
        while [[ "$#" -gt 0 ]]; do
          if [[ "$1" == "--output-path" ]]; then
            shift
            mkdir -p "$1"
            printf '{"attachments":[]}\n' >"$1/manifest.json"
          fi
          shift
        done
      else
        printf 'unexpected fake xcrun arguments: %s\n' "$*" >&2
        exit 2
      fi
    BASH
  end

  def write_fake_xcodebuild
    write_executable("xcodebuild", <<~'BASH')
      #!/bin/bash
      printf 'xcodebuild %s\n' "$*" >>"$FAKE_INVOCATION_LOG"
      if [[ "$1" == "-version" ]]; then
        printf 'Xcode 26.5\nBuild version Fake\n'
        exit 0
      fi
      if [[ "${FAKE_REQUIRE_CLEAN_ENV:-}" == "1" ]]; then
        [[ -z "${MAVIO_REAL_BACKEND_VERIFICATION_CODE:-}" ]] || exit 9
        [[ -z "${SIMCTL_CHILD_MAVIO_TEST_BASE_URL:-}" ]] || exit 9
      fi
      enumerate=0
      discovery_path=""
      result_bundle=""
      while [[ "$#" -gt 0 ]]; do
        case "$1" in
          -enumerate-tests) enumerate=1 ;;
          -test-enumeration-output-path)
            shift
            discovery_path="$1"
            ;;
          -resultBundlePath)
            shift
            result_bundle="$1"
            ;;
        esac
        shift
      done
      if [[ "$enumerate" -eq 1 ]]; then
        cp "$FAKE_XCODE_DISCOVERY_FILE" "$discovery_path"
        [[ "${FAKE_FAIL_XCODE_DISCOVERY:-}" == "1" ]] && exit 10
        exit 0
      fi
      mkdir -p "$result_bundle"
      printf 'fixture\n' >"$result_bundle/Info.plist"
      if [[ "${FAKE_HANG_XCODE_TEST:-}" == "1" ]]; then
        printf '%s' "$$" >"$FAKE_TIMEOUT_LEADER_PID_FILE"
        trap '' TERM
        /bin/bash -c 'trap "" TERM; exec /bin/sleep 30' &
        child="$!"
        printf '%s' "$child" >"$FAKE_TIMEOUT_CHILD_PID_FILE"
        wait "$child"
      fi
      [[ "${FAKE_FAIL_XCODE_TEST:-}" == "1" ]] && exit 11
      exit 0
    BASH
  end
end
