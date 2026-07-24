#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class VerifyAppUISmokeEvidenceTests < Minitest::Test
  SCRIPT = File.expand_path("verify-app-ui-smoke-evidence.rb", __dir__)
  REQUIRED_IDENTIFIERS = [
    "MavioInteractionUITests/LoggedOutLaunchTests/testLoggedOutLaunchRemainsStableAfterRelaunch()",
    "MavioInteractionUITests/AuthenticationSmokeTests/testFixedLocalAccountLogsInAndReachesHome()",
    "MavioInteractionUITests/RegistrationResetSmokeTests/testRegistersLogsOutResetsPasswordAndLogsIn()",
  ].freeze

  def test_missing_discovery_fails_without_summary
    _stdout, stderr, status, summary = run_verifier(
      discovery: nil,
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "missing discovery evidence"
    assert_nil summary
  end

  def test_positional_argument_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(passed_cases),
      extra_arguments: ["unexpected"]
    )

    refute status.success?
    assert_includes stderr, "unexpected argument"
  end

  def test_empty_discovery_fails
    _stdout, stderr, status, = run_verifier(
      discovery: "",
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "empty discovery evidence"
  end

  def test_malformed_discovery_fails
    _stdout, stderr, status, = run_verifier(
      discovery: "{",
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "could not parse discovery evidence"
  end

  def test_zero_discovery_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery([]),
      results: xcode_results([])
    )

    refute status.success?
    assert_includes stderr, "discovered zero tests"
  end

  def test_disabled_discovery_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS, disabled: [REQUIRED_IDENTIFIERS.first]),
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "discovery contains disabled tests"
  end

  def test_discovery_with_enumeration_errors_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(
        REQUIRED_IDENTIFIERS,
        errors: [{ "message" => "enumeration incomplete" }]
      ),
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "discovery contains enumeration errors"
  end

  def test_duplicate_discovery_identifier_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS + [REQUIRED_IDENTIFIERS.first]),
      results: xcode_results(passed_cases)
    )

    refute status.success?
    assert_includes stderr, "duplicate discovery identifier"
  end

  def test_wrong_discovery_target_fails
    wrong_target = "MavioTests/LoggedOutLaunchTests/testLoggedOutLaunchRemainsStableAfterRelaunch()"
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS + [wrong_target]),
      results: xcode_results(passed_cases + [[wrong_target, "Passed"]])
    )

    refute status.success?
    assert_includes stderr, "unexpected discovery test target"
  end

  def test_missing_required_smoke_identifier_fails
    identifiers = REQUIRED_IDENTIFIERS.drop(1)
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(identifiers),
      results: xcode_results(identifiers.map { |identifier| [identifier, "Passed"] })
    )

    refute status.success?
    assert_includes stderr, "missing required smoke test"
    assert_includes stderr, REQUIRED_IDENTIFIERS.first
  end

  def test_missing_results_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: nil
    )

    refute status.success?
    assert_includes stderr, "missing results evidence"
  end

  def test_empty_results_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: ""
    )

    refute status.success?
    assert_includes stderr, "empty results evidence"
  end

  def test_malformed_results_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: "{"
    )

    refute status.success?
    assert_includes stderr, "could not parse results evidence"
  end

  def test_incomplete_results_fail
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(passed_cases.drop(1))
    )

    refute status.success?
    assert_includes stderr, "did not execute discovered test"
    assert_includes stderr, REQUIRED_IDENTIFIERS.first
  end

  def test_undiscovered_result_fails
    extra = "MavioInteractionUITests/ExtraSmokeTests/testExtra()"
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(passed_cases + [[extra, "Passed"]])
    )

    refute status.success?
    assert_includes stderr, "executed undiscovered test"
    assert_includes stderr, extra
  end

  def test_duplicate_result_identifier_fails
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(passed_cases + [passed_cases.first])
    )

    refute status.success?
    assert_includes stderr, "duplicate result identifier"
  end

  def test_failed_result_fails
    cases = passed_cases
    cases[0] = [cases[0].first, "Failed"]
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(cases)
    )

    refute status.success?
    assert_includes stderr, "test did not pass"
    assert_includes stderr, "result=Failed"
  end

  def test_skipped_result_fails
    cases = passed_cases
    cases[0] = [cases[0].first, "Skipped"]
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(cases)
    )

    refute status.success?
    assert_includes stderr, "test did not pass"
    assert_includes stderr, "result=Skipped"
  end

  def test_unknown_result_fails
    cases = passed_cases
    cases[0] = [cases[0].first, "Unknown"]
    _stdout, stderr, status, = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(cases)
    )

    refute status.success?
    assert_includes stderr, "test did not pass"
    assert_includes stderr, "result=Unknown"
  end

  def test_complete_smoke_evidence_writes_summary
    stdout, stderr, status, summary = run_verifier(
      discovery: xcode_discovery(REQUIRED_IDENTIFIERS),
      results: xcode_results(passed_cases)
    )

    assert status.success?, stderr
    assert_includes stdout, "PASS MavioInteractionUITests discovered=3 executed=3 passed=3 skipped=0 failed=0 unknown=0"
    assert_equal(
      {
        "schemaVersion" => 1,
        "target" => "MavioInteractionUITests",
        "requiredIdentifiers" => REQUIRED_IDENTIFIERS.sort,
        "discovered" => 3,
        "executed" => 3,
        "passed" => 3,
        "skipped" => 0,
        "failed" => 0,
        "unknown" => 0,
      },
      JSON.parse(summary)
    )
  end

  private

  def passed_cases
    REQUIRED_IDENTIFIERS.map { |identifier| [identifier, "Passed"] }
  end

  def run_verifier(discovery:, results:, extra_arguments: [])
    Dir.mktmpdir("mavio-app-ui-smoke-evidence-probe") do |root|
      discovery_path = File.join(root, "discovery.json")
      results_path = File.join(root, "results.json")
      output_path = File.join(root, "summary.json")
      File.write(discovery_path, discovery) unless discovery.nil?
      File.write(results_path, results) unless results.nil?

      command = [
        RbConfig.ruby,
        SCRIPT,
        "--discovery", discovery_path,
        "--results", results_path,
        "--output", output_path
      ] + extra_arguments
      stdout, stderr, status = Open3.capture3(*command)
      summary = File.file?(output_path) ? File.read(output_path) : nil
      [stdout, stderr, status, summary]
    end
  end

  def xcode_discovery(identifiers, disabled: [], errors: [])
    JSON.generate(
      "errors" => errors,
      "values" => [
        {
          "enabledTests" => identifiers.map { |identifier| { "identifier" => identifier } },
          "disabledTests" => disabled.map { |identifier| { "identifier" => identifier } },
        },
      ]
    )
  end

  def xcode_results(test_cases)
    bundles = test_cases.group_by { |identifier, _result| identifier.split("/", 2).first }
    JSON.generate(
      "testNodes" => bundles.map do |target, target_cases|
        suites = target_cases.group_by { |identifier, _result| identifier.split("/", 3)[1] }
        {
          "nodeType" => "UI test bundle",
          "name" => target,
          "children" => suites.map do |suite, suite_cases|
            {
              "nodeType" => "Test Suite",
              "name" => suite,
              "children" => suite_cases.map do |identifier, result|
                {
                  "nodeType" => "Test Case",
                  "name" => identifier.split("/", 3)[2],
                  "result" => result,
                }
              end,
            }
          end,
        }
      end
    )
  end
end
