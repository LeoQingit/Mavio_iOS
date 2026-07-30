#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require "timeout"

class RunAppUnitTestsTests < Minitest::Test
  RUNNER = File.expand_path("run-app-unit-tests.sh", __dir__)
  SIMULATOR_ID = "SIM-1"
  LIVE_BACKEND_SKIPS = %w[
    MavioTests/RealBackendLifecycleTests/testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle()
    MavioTests/RealBackendAutoRefreshTests/testProactiveRefreshFreshTokenSingleFlightAndReuse()
    MavioTests/RealBackendForcedLogoutReloginTests/testInvalidatedSessionsForceLogoutAndCanRelogin()
    MavioTests/RealBackendSessionUITests/testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()
    MavioTests/RealBackendSessionUITests/testExtendedRegistrationLoginAndPasswordResetFlows()
  ].freeze
  PHASE_FIXTURES = {
    "MavioTests" => {
      kind: "xcode",
      count: 1_364,
      targets: %w[MavioTests],
      function: "phase_mavio_tests",
    },
    "MavioNetwork" => {
      kind: "swiftpm",
      count: 673,
      targets: %w[MavioNetworkTests],
      function: "phase_mavio_network",
    },
    "MavioTennisAnalysis" => {
      kind: "swiftpm",
      count: 29,
      targets: %w[MavioTennisAudioTests MavioTennisCoreTests MavioVideoClipperTests],
      function: "phase_mavio_tennis_analysis",
    },
    "MavioBackendSmoke" => {
      kind: "swiftpm",
      count: 27,
      targets: %w[MavioBackendSmokeTests],
      function: "phase_mavio_backend_smoke",
    },
  }.freeze

  def setup
    @temporary_directory = Dir.mktmpdir("mavio-app-runner-probe")
    @fake_bin = File.join(@temporary_directory, "bin")
    @logs = File.join(@temporary_directory, "logs")
    @invocations = File.join(@temporary_directory, "invocations.log")
    @child_pid_file = File.join(@temporary_directory, "child.pid")
    @discovery_child_pid_file = File.join(@temporary_directory, "discovery-child.pid")
    @discovery_leader_pid_file = File.join(@temporary_directory, "discovery-leader.pid")
    @evidence_fixtures = File.join(@temporary_directory, "evidence")
    FileUtils.mkdir_p(@fake_bin)
    FileUtils.mkdir_p(@evidence_fixtures)
    write_full_evidence_fixtures
    write_fake_xcrun
    write_fake_xcodebuild
    write_fake_swift
  end

  def teardown
    FileUtils.remove_entry(@temporary_directory) if File.exist?(@temporary_directory)
  end

  def test_failed_phase_does_not_stop_later_phases_and_retains_logs
    stdout, stderr, status = Open3.capture3(environment("FAKE_FAIL_PACKAGE" => "MavioNetwork"), RUNNER)

    refute status.success?
    assert_includes stdout + stderr, "FAIL MavioNetwork"
    assert_includes stdout, "PASS MavioTennisAnalysis", diagnostics(stdout, stderr)
    assert_includes stdout, "PASS MavioBackendSmoke", diagnostics(stdout, stderr)
    assert File.file?(File.join(@logs, "MavioNetwork", "run.log"))
    assert File.file?(File.join(@logs, "MavioTennisAnalysis", "summary.json"))
    assert File.file?(File.join(@logs, "MavioBackendSmoke", "summary.json"))
    invocations = File.read(@invocations)
    assert_includes invocations, "MavioNetwork"
    assert_includes invocations, "MavioTennisAnalysis"
    assert_includes invocations, "MavioBackendSmoke"
  end

  def test_term_terminates_active_phase_child_process
    stdin, stdout, stderr, wait_thread = Open3.popen3(
      environment("FAKE_SLEEP_XCODEBUILD" => "1"),
      RUNNER
    )
    stdin.close
    Timeout.timeout(10) { sleep 0.02 until File.file?(@child_pid_file) }
    child_pid = Integer(File.read(@child_pid_file))
    Process.kill("TERM", wait_thread.pid)
    status = Timeout.timeout(10) { wait_thread.value }
    stdout.close
    stderr.close

    refute status.success?
    refute process_alive?(child_pid), "TERM left child #{child_pid} running"
    assert File.file?(File.join(@logs, "MavioTests", "run.log"))
  ensure
    Process.kill("KILL", wait_thread.pid) if wait_thread&.alive?
    Process.kill("KILL", child_pid) if child_pid && process_alive?(child_pid)
  end

  def test_signal_cleanup_window_ignores_repeated_int_and_term
    assert_includes File.read(RUNNER), "trap '' INT TERM"
  end

  def test_term_terminates_nested_simulator_discovery_child_process
    stdin, stdout, stderr, wait_thread = Open3.popen3(
      environment("FAKE_SLEEP_SIMCTL_LIST" => "1"),
      RUNNER
    )
    stdin.close
    Timeout.timeout(10) { sleep 0.02 until File.file?(@discovery_child_pid_file) }
    discovery_child_pid = Integer(File.read(@discovery_child_pid_file))
    Process.kill("TERM", wait_thread.pid)
    status = Timeout.timeout(10) { wait_thread.value }
    stdout.close
    stderr.close

    refute status.success?
    refute process_alive?(discovery_child_pid), "TERM left discovery child #{discovery_child_pid} running"
    assert File.file?(File.join(@logs, "MavioTests", "run.log"))
  ensure
    Process.kill("KILL", wait_thread.pid) if wait_thread&.alive?
    Process.kill("KILL", discovery_child_pid) if discovery_child_pid && process_alive?(discovery_child_pid)
  end

  def test_phase_timeout_kills_simulator_discovery_leader_and_child_that_ignore_term
    _stdout, _stderr, status = Open3.capture3(
      environment(
        "FAKE_SLEEP_SIMCTL_LIST" => "1",
        "FAKE_IGNORE_DISCOVERY_TERM" => "1",
        "FAKE_RECORD_DISCOVERY_LEADER" => "1",
        "MAVIO_APP_TEST_TIMEOUT_SECONDS" => "3"
      ),
      RUNNER
    )
    discovery_child_pid = Integer(File.read(@discovery_child_pid_file))
    discovery_leader_pid = Integer(File.read(@discovery_leader_pid_file))

    refute status.success?
    refute process_alive?(discovery_leader_pid), "timeout left discovery leader #{discovery_leader_pid} running"
    refute process_alive?(discovery_child_pid), "TERM/KILL left discovery child #{discovery_child_pid} running"
    assert File.file?(File.join(@logs, "MavioTests", "run.log"))
  end

  def test_physical_destination_override_is_rejected_before_xcodebuild
    stdout, stderr, status = Open3.capture3(
      environment("MAVIO_IOS_TEST_DESTINATION" => "platform=iOS,id=PHYSICAL-1"),
      RUNNER
    )

    refute status.success?
    assert_includes stdout + stderr, "not an available iOS Simulator UDID"
    refute File.exist?(@invocations) && File.read(@invocations).include?("xcodebuild")
  end

  def test_real_backend_environment_is_removed_from_host_and_simulator_without_printing_values
    secret = "do-not-print-this-value"
    stdout, stderr, status = Open3.capture3(
      environment(
        "MAVIO_REAL_BACKEND_VERIFICATION_CODE" => secret,
        "SIMCTL_CHILD_MAVIO_TEST_BASE_URL" => secret,
        "FAKE_REJECT_REAL_BACKEND_ENV" => "1"
      ),
      RUNNER
    )

    assert status.success?, diagnostics(stdout, stderr)
    refute_includes stdout + stderr, secret
    invocations = File.read(@invocations)
    assert_includes invocations, "simctl bootstatus #{SIMULATOR_ID} -b"
    assert_includes invocations, "launchctl unsetenv MAVIO_REAL_BACKEND_VERIFICATION_CODE"
    assert_includes invocations, "launchctl unsetenv SIMCTL_CHILD_MAVIO_TEST_BASE_URL"
  end

  def test_invalid_coverage_mode_is_rejected_before_xcodebuild
    stdout, stderr, status = Open3.capture3(
      environment("MAVIO_APP_ENABLE_COVERAGE" => "yes"),
      RUNNER
    )

    refute status.success?
    assert_includes stdout + stderr, "MAVIO_APP_ENABLE_COVERAGE must be 0 or 1"
    refute File.exist?(@invocations) && File.read(@invocations).include?("xcodebuild")
  end

  def test_missing_inventory_validator_fails_before_any_test_tool_and_retains_preflight_log
    fixture_root = File.join(@temporary_directory, "missing-validator-repo")
    fixture_runner = install_runner_fixture(fixture_root, include_validator: false)

    stdout, stderr, status = Open3.capture3(environment, fixture_runner)

    refute status.success?
    assert_includes stdout + stderr, "missing inventory validator"
    refute test_tool_invoked?, diagnostics(stdout, stderr)
    preflight_log = File.join(@logs, "preflight", "inventory-validation.log")
    assert File.file?(preflight_log), diagnostics(stdout, stderr)
    assert_includes File.read(preflight_log), "missing inventory validator"
  end

  def test_missing_inventory_evidence_fails_before_any_test_tool
    fixture_root = File.join(@temporary_directory, "missing-evidence-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    FileUtils.rm(File.join(fixture_root, "docs/app-automation-test-inventory.json"))

    stdout, stderr, status = Open3.capture3(environment, fixture_runner)

    refute status.success?
    assert_includes stdout + stderr, "missing inventory evidence"
    refute test_tool_invoked?, diagnostics(stdout, stderr)
    assert File.file?(File.join(@logs, "preflight", "inventory-validation.log"))
  end

  def test_internal_phase_cli_revalidates_inventory_before_simulator_discovery
    fixture_root = File.join(@temporary_directory, "internal-phase-stale-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    File.write(File.join(fixture_root, "MavioTests/AddedTests.swift"), "final class AddedTests {}\n")

    stdout, stderr, status = Open3.capture3(
      environment,
      fixture_runner,
      "__run_phase",
      "list_ios_simulators"
    )

    refute status.success?
    assert_includes stdout + stderr, "source fingerprint mismatch"
    refute test_tool_invoked?, diagnostics(stdout, stderr)
    assert File.file?(File.join(@logs, "preflight", "inventory-validation.log"))
  end

  def test_stale_preflight_removes_a_preexisting_success_marker
    fixture_root = File.join(@temporary_directory, "stale-marker-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    success_marker = File.join(@logs, "preflight", "inventory-validation.success")
    FileUtils.mkdir_p(File.dirname(success_marker))
    File.write(success_marker, "old success\n")
    File.write(File.join(fixture_root, "MavioTests/AddedTests.swift"), "final class AddedTests {}\n")

    stdout, stderr, status = Open3.capture3(environment, fixture_runner)

    refute status.success?
    assert_includes stdout + stderr, "source fingerprint mismatch"
    refute File.exist?(success_marker), "stale success marker survived a failed preflight"
    refute test_tool_invoked?, diagnostics(stdout, stderr)
  end

  def test_stale_inventory_changes_fail_before_any_test_tool
    mutations = {
      "app-test-added" => lambda { |root|
        File.write(File.join(root, "MavioTests/AddedTests.swift"), "final class AddedTests {}\n")
      },
      "app-test-removed" => lambda { |root|
        FileUtils.rm(File.join(root, "MavioTests/AppSecondTests.swift"))
      },
      "package-test-added" => lambda { |root|
        File.write(
          File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests/AddedTests.swift"),
          "final class AddedTests {}\n"
        )
      },
      "package-test-removed" => lambda { |root|
        FileUtils.rm(
          File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkSecondTests.swift")
        )
      },
      "shared-scheme-changed" => lambda { |root|
        path = File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme")
        File.write(path, "#{File.read(path)}\n<!-- changed -->\n")
      },
      "test-plan-changed" => lambda { |root|
        path = File.join(root, "TestPlans/AppAutomation.xctestplan")
        File.write(path, "{\"configurations\":[{\"name\":\"changed\"}]}\n")
      },
      "workflow-changed" => lambda { |root|
        path = File.join(root, ".github/workflows/app-unit.yml")
        File.write(path, "#{File.read(path)}# changed\n")
      },
      "workflow-reachable-runner-changed" => lambda { |root|
        path = File.join(root, "Scripts/run-app-unit-helper.sh")
        File.write(path, "#{File.read(path)}# changed\n")
      },
    }

    mutations.each do |label, mutate|
      fixture_root = File.join(@temporary_directory, "stale-#{label}")
      fixture_runner = install_inventory_fixture(fixture_root)
      mutate.call(fixture_root)
      FileUtils.rm_f(@invocations)
      run_logs = File.join(@logs, label)

      stdout, stderr, status = Open3.capture3(
        environment("MAVIO_APP_TEST_LOG_DIR" => run_logs),
        fixture_runner
      )

      refute status.success?, "#{label} unexpectedly passed\n#{diagnostics(stdout, stderr)}"
      assert_includes stdout + stderr, "source fingerprint mismatch", label
      refute test_tool_invoked?, "#{label} invoked a test tool\n#{diagnostics(stdout, stderr)}"
      assert File.file?(File.join(run_logs, "preflight", "inventory-validation.log")), label
    end
  end

  def test_refreshed_inventory_restores_preflight_and_keeps_expected_counts
    fixture_root = File.join(@temporary_directory, "refreshed-inventory-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    File.write(File.join(fixture_root, "MavioTests/AddedTests.swift"), "final class AddedTests {}\n")
    refresh_inventory_fingerprint(fixture_root)

    stdout, stderr, status = Open3.capture3(environment, fixture_runner)

    assert status.success?, diagnostics(stdout, stderr)
    assert_includes stdout, "PASS inventory fingerprint preflight"
    evidence = JSON.parse(File.read(File.join(fixture_root, "docs/app-automation-test-inventory.json")))
    counts = evidence.fetch("collections").to_h { |entry| [entry.fetch("name"), entry.fetch("count")] }
    assert_equal(
      {
        "MavioTests" => 1_364,
        "MavioInteractionUITests" => 8,
        "MavioNetworkTests" => 673,
        "MavioTennisAnalysis" => 29,
        "MavioBackendSmokeTests" => 27,
      },
      counts
    )
    assert_equal 2_093, evidence.fetch("canonicalDeterministicCount")
  end

  def test_postflight_rejects_persistent_inventory_drift_after_all_phases_pass
    mutations = %w[
      app-test-added
      app-test-removed
      package-test-added
      package-test-removed
      shared-scheme-changed
      workflow-runner-changed
    ]

    mutations.each do |mutation|
      fixture_root = File.join(@temporary_directory, "postflight-#{mutation}")
      fixture_runner = install_inventory_fixture(fixture_root)
      FileUtils.rm_f(@invocations)
      run_logs = File.join(@logs, mutation)

      stdout, stderr, status = Open3.capture3(
        environment(
          "MAVIO_APP_TEST_LOG_DIR" => run_logs,
          "FAKE_POSTFLIGHT_MUTATION" => mutation,
          "FAKE_MUTATION_ROOT" => fixture_root
        ),
        fixture_runner
      )

      refute status.success?, "#{mutation} unexpectedly passed\n#{diagnostics(stdout, stderr)}"
      assert_includes stdout, "PASS MavioBackendSmoke", mutation
      assert_includes stdout + stderr, "source fingerprint mismatch", mutation
      assert test_tool_invoked?, "#{mutation} did not execute the test tools"
      postflight_log = File.join(run_logs, "postflight", "inventory-validation.log")
      assert File.file?(postflight_log), mutation
      assert_includes File.read(postflight_log), "source fingerprint mismatch", mutation
    end
  end

  def test_coverage_mode_instruments_only_the_mavio_tests_execution
    stdout, stderr, status = Open3.capture3(
      environment("MAVIO_APP_ENABLE_COVERAGE" => "1"),
      RUNNER
    )

    assert status.success?, diagnostics(stdout, stderr)
    invocations = File.readlines(@invocations).grep(/\Axcodebuild /)
    enumeration = invocations.fetch(0)
    execution = invocations.fetch(1)
    refute_includes enumeration, "-enableCodeCoverage"
    assert_includes execution, "-enableCodeCoverage YES"
    assert_equal 1, invocations.count { |line| line.include?("-enableCodeCoverage") }
  end

  def test_xcode_discovery_with_one_fewer_inventory_test_fails_before_execution
    fixture_root = File.join(@temporary_directory, "xcode-discovery-fewer-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    poisoned = write_poisoned_discovery("MavioTests", "fewer")
    stdout, stderr, status = Open3.capture3(
      environment("FAKE_XCODE_DISCOVERY_FILE" => poisoned),
      fixture_runner
    )

    refute status.success?
    assert_includes stdout + stderr, "MavioTests discovery count mismatch: expected=1364 actual=1363"
    xcode_invocations = File.readlines(@invocations).grep(/\Axcodebuild /)
    assert_equal 1, xcode_invocations.length, diagnostics(stdout, stderr)
    refute_includes xcode_invocations.first, "-resultBundlePath"
  end

  def test_xcode_discovery_poisons_fail_before_execution
    assert_discovery_poisons_fail_before_execution("MavioTests")
  end

  def test_every_swiftpm_discovery_poison_fails_before_execution
    %w[MavioNetwork MavioTennisAnalysis MavioBackendSmoke].each do |phase|
      assert_discovery_poisons_fail_before_execution(phase)
    end
  end

  def test_expected_discovery_count_has_no_environment_override
    fixture_root = File.join(@temporary_directory, "no-count-override-repo")
    fixture_runner = install_inventory_fixture(fixture_root)
    poisoned = write_poisoned_discovery("MavioTests", "fewer")

    stdout, stderr, status = Open3.capture3(
      environment(
        "FAKE_XCODE_DISCOVERY_FILE" => poisoned,
        "MAVIO_APP_EXPECTED_TEST_COUNT" => "1339"
      ),
      fixture_runner,
      "__run_phase",
      "phase_mavio_tests"
    )

    refute status.success?
    assert_includes stdout + stderr, "expected=1364 actual=1363"
    assert_equal 1, File.readlines(@invocations).grep(/\Axcodebuild /).length
  end

  private

  def environment(overrides = {})
    {
      "PATH" => "#{@fake_bin}:/usr/bin:/bin:/usr/sbin:/sbin",
      "MAVIO_APP_TEST_LOG_DIR" => @logs,
      "MAVIO_IOS_TEST_DESTINATION" => "platform=iOS Simulator,id=#{SIMULATOR_ID}",
      "MAVIO_APP_TEST_TIMEOUT_SECONDS" => "10",
      "MAVIO_APP_TEST_TERMINATION_GRACE_SECONDS" => "1",
      "FAKE_INVOCATION_LOG" => @invocations,
      "FAKE_CHILD_PID_FILE" => @child_pid_file,
      "FAKE_DISCOVERY_CHILD_PID_FILE" => @discovery_child_pid_file,
      "FAKE_DISCOVERY_LEADER_PID_FILE" => @discovery_leader_pid_file,
      "FAKE_XCODE_DISCOVERY_FILE" => fixture_path("MavioTests", "discovery.json"),
      "FAKE_XCODE_RESULTS_FILE" => fixture_path("MavioTests", "results.json"),
      "FAKE_MAVIO_NETWORK_DISCOVERY_FILE" => fixture_path("MavioNetwork", "discovery.txt"),
      "FAKE_MAVIO_NETWORK_RESULTS_FILE" => fixture_path("MavioNetwork", "results.xml"),
      "FAKE_MAVIO_TENNIS_ANALYSIS_DISCOVERY_FILE" => fixture_path("MavioTennisAnalysis", "discovery.txt"),
      "FAKE_MAVIO_TENNIS_ANALYSIS_RESULTS_FILE" => fixture_path("MavioTennisAnalysis", "results.xml"),
      "FAKE_MAVIO_BACKEND_SMOKE_DISCOVERY_FILE" => fixture_path("MavioBackendSmoke", "discovery.txt"),
      "FAKE_MAVIO_BACKEND_SMOKE_RESULTS_FILE" => fixture_path("MavioBackendSmoke", "results.xml")
    }.merge(overrides)
  end

  def process_alive?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  end

  def diagnostics(stdout, stderr)
    logs = Dir[File.join(@logs, "*", "*")].select { |path| File.file?(path) }.sort.map do |path|
      "#{path}:\n#{File.read(path)}"
    end.join("\n")
    "#{stdout}\n#{stderr}\n#{logs}"
  end

  def test_tool_invoked?
    return false unless File.file?(@invocations)

    File.foreach(@invocations).any? do |line|
      line.start_with?("xcrun ", "xcodebuild ", "MavioNetwork ", "MavioTennisAnalysis ", "MavioBackendSmoke ")
    end
  end

  def install_runner_fixture(root, include_validator: true)
    scripts = File.join(root, "Scripts")
    FileUtils.mkdir_p(scripts)
    runner = File.join(scripts, "run-app-unit-tests.sh")
    FileUtils.cp(RUNNER, runner)
    FileUtils.cp(File.expand_path("verify-app-unit-test-evidence.rb", __dir__), scripts)
    if include_validator
      FileUtils.cp(File.expand_path("validate-app-automation-plan.rb", __dir__), scripts)
    end
    runner
  end

  def install_inventory_fixture(root)
    runner = install_runner_fixture(root)
    FileUtils.mkdir_p(File.join(root, "docs"))
    FileUtils.mkdir_p(File.join(root, ".github/workflows"))
    FileUtils.mkdir_p(File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes"))
    FileUtils.mkdir_p(File.join(root, "MavioTests"))
    FileUtils.mkdir_p(File.join(root, "MavioInteractionUITests"))
    FileUtils.mkdir_p(File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests"))
    FileUtils.mkdir_p(File.join(root, "Packages/MavioTennisAnalysis/Tests/MavioTennisCoreTests"))
    FileUtils.mkdir_p(File.join(root, "Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests"))
    FileUtils.mkdir_p(File.join(root, "TestPlans"))

    File.write(
      File.join(root, "Mavio.xcodeproj/project.pbxproj"),
      <<~PBX
        B400 /* MavioInteractionUITests */ = {
          isa = PBXNativeTarget;
          name = MavioInteractionUITests;
          productType = "com.apple.product-type.bundle.ui-testing";
        };
      PBX
    )
    File.write(
      File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme"),
      <<~XML
        <Scheme>
          <TestAction>
            <Testables>
              <TestableReference skipped = "NO">
                <BuildableReference BlueprintName = "MavioInteractionUITests" />
              </TestableReference>
            </Testables>
          </TestAction>
        </Scheme>
      XML
    )
    File.write(
      File.join(root, "MavioInteractionUITests/InteractiveSwipeBackTests.swift"),
      <<~SWIFT
        import XCTest
        final class InteractiveSwipeBackTests: XCTestCase {
            func testLaunchesApp() {
                XCUIApplication().launch()
            }
        }
      SWIFT
    )
    File.write(File.join(root, "MavioTests/AppTests.swift"), "final class AppTests {}\n")
    File.write(File.join(root, "MavioTests/AppSecondTests.swift"), "final class AppSecondTests {}\n")
    File.write(File.join(root, "Packages/MavioNetwork/Package.swift"), "// swift-tools-version: 6.0\n")
    File.write(
      File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkTests.swift"),
      "final class NetworkTests {}\n"
    )
    File.write(
      File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkSecondTests.swift"),
      "final class NetworkSecondTests {}\n"
    )
    File.write(File.join(root, "Packages/MavioTennisAnalysis/Package.swift"), "// swift-tools-version: 6.0\n")
    File.write(
      File.join(root, "Packages/MavioTennisAnalysis/Tests/MavioTennisCoreTests/CoreTests.swift"),
      "final class CoreTests {}\n"
    )
    File.write(File.join(root, "Tools/MavioBackendSmoke/Package.swift"), "// swift-tools-version: 6.0\n")
    File.write(
      File.join(root, "Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/SmokeTests.swift"),
      "final class SmokeTests {}\n"
    )
    File.write(File.join(root, "TestPlans/AppAutomation.xctestplan"), "{\"configurations\":[]}\n")
    File.write(
      File.join(root, "Scripts/run-app-unit-helper.sh"),
      "#!/usr/bin/env bash\nexec Scripts/run-app-unit-tests.sh\n"
    )
    File.write(
      File.join(root, ".github/workflows/app-unit.yml"),
      "steps:\n  - run: Scripts/run-app-unit-helper.sh\n"
    )
    File.write(
      File.join(root, "docs/app-automation-test-plan.md"),
      <<~MARKDOWN
        # Inventory fixture

        Shared `Mavio.xcscheme` runs real `XCUIApplication` interaction tests.

        | 测试集合 | 类型 | 已发现测试 | CI |
        | --- | --- | ---: | --- |
        | `MavioTests` | unit | 1,364 | canonical |
        | `MavioInteractionUITests` | UI | 8 | separate |
        | `MavioNetworkTests` | package | 673 | canonical |
        | `MavioTennisAnalysis` | package | 29 | canonical |
        | `MavioBackendSmokeTests` | package | 27 | canonical |

        Machine-readable deterministic total: `canonicalDeterministicCount=2093`.
      MARKDOWN
    )
    write_inventory_evidence(root, "0" * 64)
    refresh_inventory_fingerprint(root)
    runner
  end

  def write_inventory_evidence(root, fingerprint)
    evidence = {
      "schemaVersion" => 1,
      "snapshotDate" => "2026-07-23",
      "toolchain" => "Xcode 26.6 (17F113)",
      "sourceFingerprint" => fingerprint,
      "xcodeDisabledTests" => 0,
      "canonicalDeterministicCount" => 2_093,
      "collections" => [
        { "name" => "MavioTests", "count" => 1_364 },
        { "name" => "MavioInteractionUITests", "count" => 8 },
        { "name" => "MavioNetworkTests", "count" => 673 },
        { "name" => "MavioTennisAnalysis", "count" => 29 },
        { "name" => "MavioBackendSmokeTests", "count" => 27 },
      ],
    }
    File.write(
      File.join(root, "docs/app-automation-test-inventory.json"),
      JSON.pretty_generate(evidence)
    )
  end

  def refresh_inventory_fingerprint(root)
    validator = File.join(root, "Scripts/validate-app-automation-plan.rb")
    _stdout, stderr, status = Open3.capture3(
      RbConfig.ruby,
      "--disable=gems",
      validator,
      "--root",
      root
    )
    refute status.success?, "zero fingerprint unexpectedly passed"
    fingerprint = stderr[/current=([0-9a-f]{64})/, 1]
    refute_nil fingerprint, stderr
    evidence_path = File.join(root, "docs/app-automation-test-inventory.json")
    evidence = JSON.parse(File.read(evidence_path))
    evidence["sourceFingerprint"] = fingerprint
    File.write(evidence_path, JSON.pretty_generate(evidence))
  end

  def assert_discovery_poisons_fail_before_execution(phase)
    diagnostics_by_poison = {
      "fewer" => "discovery count mismatch",
      "extra" => "discovery count mismatch",
      "wrong-target" => "unexpected discovery test target",
      "duplicate" => "duplicate discovery identifier",
    }
    config = PHASE_FIXTURES.fetch(phase)

    diagnostics_by_poison.each do |poison, expected_diagnostic|
      fixture_root = File.join(@temporary_directory, "#{phase}-#{poison}-repo")
      fixture_runner = install_inventory_fixture(fixture_root)
      run_logs = File.join(@logs, "#{phase}-#{poison}")
      FileUtils.rm_f(@invocations)
      discovery_path = write_poisoned_discovery(phase, poison)
      discovery_variable =
        case phase
        when "MavioTests" then "FAKE_XCODE_DISCOVERY_FILE"
        when "MavioNetwork" then "FAKE_MAVIO_NETWORK_DISCOVERY_FILE"
        when "MavioTennisAnalysis" then "FAKE_MAVIO_TENNIS_ANALYSIS_DISCOVERY_FILE"
        when "MavioBackendSmoke" then "FAKE_MAVIO_BACKEND_SMOKE_DISCOVERY_FILE"
        end

      stdout, stderr, status = Open3.capture3(
        environment(
          "MAVIO_APP_TEST_LOG_DIR" => run_logs,
          discovery_variable => discovery_path
        ),
        fixture_runner,
        "__run_phase",
        config.fetch(:function)
      )

      refute status.success?, "#{phase} #{poison} unexpectedly passed"
      assert_includes stdout + stderr, expected_diagnostic, "#{phase} #{poison}"
      phase_invocations =
        if config.fetch(:kind) == "xcode"
          File.readlines(@invocations).grep(/\Axcodebuild /)
        else
          File.readlines(@invocations).grep(/\A#{Regexp.escape(phase)} /)
        end
      assert_equal 1, phase_invocations.length, "#{phase} #{poison}\n#{diagnostics(stdout, stderr)}"
      if config.fetch(:kind) == "xcode"
        refute_includes phase_invocations.first, "-resultBundlePath", "#{phase} #{poison}"
      else
        assert phase_invocations.first.rstrip.end_with?(" list"), "#{phase} #{poison}: #{phase_invocations.first}"
        refute_includes phase_invocations.first, "--xunit-output", "#{phase} #{poison}"
      end
    end
  end

  def fixture_path(phase, filename)
    File.join(@evidence_fixtures, phase, filename)
  end

  def phase_identifiers(phase)
    config = PHASE_FIXTURES.fetch(phase)
    generated_count = config.fetch(:count)
    identifiers =
      if phase == "MavioTests"
        LIVE_BACKEND_SKIPS.dup
      else
        []
      end
    (generated_count - identifiers.length).times do |index|
      target = config.fetch(:targets).fetch(index % config.fetch(:targets).length)
      identifiers <<
        if config.fetch(:kind) == "xcode"
          "#{target}/GeneratedTests/test#{index}()"
        else
          "#{target}.GeneratedTests/test#{index}"
        end
    end
    identifiers
  end

  def write_full_evidence_fixtures
    PHASE_FIXTURES.each_key do |phase|
      FileUtils.mkdir_p(File.join(@evidence_fixtures, phase))
      identifiers = phase_identifiers(phase)
      if PHASE_FIXTURES.fetch(phase).fetch(:kind) == "xcode"
        File.write(fixture_path(phase, "discovery.json"), xcode_discovery(identifiers))
        cases = identifiers.map do |identifier|
          [identifier, LIVE_BACKEND_SKIPS.include?(identifier) ? "Skipped" : "Passed"]
        end
        File.write(fixture_path(phase, "results.json"), xcode_results(cases))
      else
        File.write(fixture_path(phase, "discovery.txt"), identifiers.join("\n") + "\n")
        File.write(fixture_path(phase, "results.xml"), swiftpm_results(identifiers))
      end
    end
  end

  def write_poisoned_discovery(phase, poison)
    identifiers = phase_identifiers(phase)
    poisoned =
      case poison
      when "fewer"
        identifiers[0...-1]
      when "extra"
        identifiers + [extra_identifier(phase)]
      when "wrong-target"
        [wrong_target_identifier(phase)] + identifiers.drop(1)
      when "duplicate"
        identifiers[0...-1] + [identifiers.first]
      else
        raise "unknown poison #{poison}"
      end
    extension = PHASE_FIXTURES.fetch(phase).fetch(:kind) == "xcode" ? "json" : "txt"
    path = File.join(@evidence_fixtures, phase, "poison-#{poison}.#{extension}")
    contents =
      if extension == "json"
        xcode_discovery(poisoned)
      else
        poisoned.join("\n") + "\n"
      end
    File.write(path, contents)
    path
  end

  def extra_identifier(phase)
    config = PHASE_FIXTURES.fetch(phase)
    target = config.fetch(:targets).first
    config.fetch(:kind) == "xcode" ?
      "#{target}/GeneratedTests/testExtra()" :
      "#{target}.GeneratedTests/testExtra"
  end

  def wrong_target_identifier(phase)
    PHASE_FIXTURES.fetch(phase).fetch(:kind) == "xcode" ?
      "WrongTests/GeneratedTests/testWrong()" :
      "WrongTests.GeneratedTests/testWrong"
  end

  def xcode_discovery(identifiers)
    JSON.generate(
      "values" => [
        {
          "enabledTests" => identifiers.map { |identifier| { "identifier" => identifier } },
          "disabledTests" => []
        }
      ]
    )
  end

  def xcode_results(test_cases)
    bundles = test_cases.group_by { |identifier, _result| identifier.split("/", 2).first }
    JSON.generate(
      "testNodes" => bundles.map do |target, target_cases|
        suites = target_cases.group_by { |identifier, _result| identifier.split("/", 3)[1] }
        {
          "nodeType" => "Unit test bundle",
          "name" => target,
          "children" => suites.map do |suite, suite_cases|
            {
              "nodeType" => "Test Suite",
              "name" => suite,
              "children" => suite_cases.map do |identifier, result|
                { "nodeType" => "Test Case", "name" => identifier.split("/", 3)[2], "result" => result }
              end
            }
          end
        }
      end
    )
  end

  def swiftpm_results(identifiers)
    cases = identifiers.map do |identifier|
      test_class, test_name = identifier.split("/", 2)
      "<testcase classname=\"#{test_class}\" name=\"#{test_name}\"/>"
    end.join
    "<?xml version=\"1.0\"?><testsuites><testsuite>#{cases}</testsuite></testsuites>\n"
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
      if [[ "$1 $2 $3 $4" == "simctl list -j devices" ]]; then
        if [[ "${FAKE_SLEEP_SIMCTL_LIST:-}" == "1" ]]; then
          [[ "${FAKE_RECORD_DISCOVERY_LEADER:-}" == "1" ]] && printf '%s' "$$" >"$FAKE_DISCOVERY_LEADER_PID_FILE"
          if [[ "${FAKE_IGNORE_DISCOVERY_TERM:-}" == "1" ]]; then
            trap '' TERM
            /bin/bash -c 'trap "" TERM; exec /bin/sleep 30' &
          else
            /bin/sleep 30 &
          fi
          child=$!
          printf '%s' "$child" >"$FAKE_DISCOVERY_CHILD_PID_FILE"
          wait "$child"
        fi
        printf '%s\n' '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-5":[{"udid":"SIM-1","name":"iPhone Probe","state":"Booted","isAvailable":true}]}}'
      elif [[ "$1 $2" == "simctl bootstatus" ]]; then
        exit 0
      elif [[ "$1 $2 $3" == "simctl spawn SIM-1" ]]; then
        exit 0
      elif [[ "$1 $2 $3" == "xcresulttool get test-results" ]]; then
        cat "$FAKE_XCODE_RESULTS_FILE"
      else
        printf 'unexpected fake xcrun args: %s\n' "$*" >&2
        exit 2
      fi
    BASH
  end

  def write_fake_xcodebuild
    write_executable("xcodebuild", <<~'BASH')
      #!/bin/bash
      printf 'xcodebuild %s\n' "$*" >>"$FAKE_INVOCATION_LOG"
      if [[ "${FAKE_REJECT_REAL_BACKEND_ENV:-}" == "1" ]]; then
        [[ -z "${MAVIO_REAL_BACKEND_VERIFICATION_CODE:-}" ]] || exit 9
        [[ -z "${SIMCTL_CHILD_MAVIO_TEST_BASE_URL:-}" ]] || exit 9
      fi
      if [[ "${FAKE_SLEEP_XCODEBUILD:-}" == "1" ]]; then
        /bin/sleep 30 &
        child=$!
        printf '%s' "$child" >"$FAKE_CHILD_PID_FILE"
        wait "$child"
      fi
      while [[ "$#" -gt 0 ]]; do
        if [[ "$1" == "-test-enumeration-output-path" ]]; then
          shift
          cp "$FAKE_XCODE_DISCOVERY_FILE" "$1"
        elif [[ "$1" == "-resultBundlePath" ]]; then
          shift
          mkdir -p "$1"
        fi
        shift
      done
    BASH
  end

  def write_fake_swift
    write_executable("swift", <<~'BASH')
      #!/bin/bash
      args=("$@")
      package=""
      xunit=""
      for ((index=0; index<${#args[@]}; index++)); do
        [[ "${args[$index]}" == "--package-path" ]] && package="${args[$((index + 1))]}"
        [[ "${args[$index]}" == "--xunit-output" ]] && xunit="${args[$((index + 1))]}"
      done
      if [[ "$package" == *MavioNetwork* ]]; then phase=MavioNetwork
      elif [[ "$package" == *MavioTennisAnalysis* ]]; then phase=MavioTennisAnalysis
      else phase=MavioBackendSmoke
      fi
      case "$phase" in
        MavioNetwork)
          discovery_file="$FAKE_MAVIO_NETWORK_DISCOVERY_FILE"
          results_file="$FAKE_MAVIO_NETWORK_RESULTS_FILE"
          ;;
        MavioTennisAnalysis)
          discovery_file="$FAKE_MAVIO_TENNIS_ANALYSIS_DISCOVERY_FILE"
          results_file="$FAKE_MAVIO_TENNIS_ANALYSIS_RESULTS_FILE"
          ;;
        MavioBackendSmoke)
          discovery_file="$FAKE_MAVIO_BACKEND_SMOKE_DISCOVERY_FILE"
          results_file="$FAKE_MAVIO_BACKEND_SMOKE_RESULTS_FILE"
          ;;
      esac
      printf '%s %s\n' "$phase" "$*" >>"$FAKE_INVOCATION_LOG"
      if [[ "${args[${#args[@]}-1]}" == "list" ]]; then
        cat "$discovery_file"
        exit 0
      fi
      if [[ "$phase" == "MavioBackendSmoke" && -n "${FAKE_POSTFLIGHT_MUTATION:-}" ]]; then
        marker="$FAKE_MUTATION_ROOT/.postflight-mutation-applied"
        if [[ ! -e "$marker" ]]; then
          case "$FAKE_POSTFLIGHT_MUTATION" in
            app-test-added)
              printf 'final class AddedTests {}\n' >"$FAKE_MUTATION_ROOT/MavioTests/AddedTests.swift"
              ;;
            app-test-removed)
              rm "$FAKE_MUTATION_ROOT/MavioTests/AppSecondTests.swift"
              ;;
            package-test-added)
              printf 'final class AddedTests {}\n' >"$FAKE_MUTATION_ROOT/Packages/MavioNetwork/Tests/MavioNetworkTests/AddedTests.swift"
              ;;
            package-test-removed)
              rm "$FAKE_MUTATION_ROOT/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkSecondTests.swift"
              ;;
            shared-scheme-changed)
              printf '\n<!-- changed -->\n' >>"$FAKE_MUTATION_ROOT/Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme"
              ;;
            workflow-runner-changed)
              printf '# changed\n' >>"$FAKE_MUTATION_ROOT/Scripts/run-app-unit-helper.sh"
              ;;
            *)
              printf 'unexpected mutation: %s\n' "$FAKE_POSTFLIGHT_MUTATION" >&2
              exit 3
              ;;
          esac
          : >"$marker"
        fi
      fi
      [[ -n "$xunit" ]] || { printf 'missing --xunit-output\n' >&2; exit 2; }
      cp "$results_file" "$xunit"
      [[ "${FAKE_FAIL_PACKAGE:-}" == "$phase" ]] && exit 7
      exit 0
    BASH
  end
end
