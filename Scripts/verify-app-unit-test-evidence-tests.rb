#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class VerifyAppUnitTestEvidenceTests < Minitest::Test
  SCRIPT = File.expand_path("verify-app-unit-test-evidence.rb", __dir__)
  PHASES = {
    "MavioTests" => {
      kind: "xcode",
      collection: "MavioTests",
      count: 1_340,
      targets: %w[MavioTests],
    },
    "MavioNetwork" => {
      kind: "swiftpm",
      collection: "MavioNetworkTests",
      count: 673,
      targets: %w[MavioNetworkTests],
    },
    "MavioTennisAnalysis" => {
      kind: "swiftpm",
      collection: "MavioTennisAnalysis",
      count: 29,
      targets: %w[MavioTennisAudioTests MavioTennisCoreTests MavioVideoClipperTests],
    },
    "MavioBackendSmoke" => {
      kind: "swiftpm",
      collection: "MavioBackendSmokeTests",
      count: 27,
      targets: %w[MavioBackendSmokeTests],
    },
  }.freeze

  def test_missing_structured_result_fails
    identifiers = phase_identifiers("MavioTests")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: nil
    )

    refute status.success?
    assert_includes stderr, "missing results evidence"
  end

  def test_zero_discovered_tests_fails
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery([]),
      results: xcode_results([])
    )

    refute status.success?
    assert_includes stderr, "discovered zero tests"
  end

  def test_incomplete_xcode_execution_fails
    identifiers = phase_identifiers("MavioTests")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: xcode_results(identifiers.drop(1).map { |identifier| [identifier, "Passed"] })
    )

    refute status.success?
    assert_includes stderr, "did not execute discovered test"
    assert_includes stderr, identifiers.first
  end

  def test_failed_xcode_test_fails
    identifiers = phase_identifiers("MavioTests")
    cases = identifiers.map { |identifier| [identifier, "Passed"] }
    cases[10][1] = "Failed"
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: xcode_results(cases)
    )

    refute status.success?
    assert_includes stderr, "test did not pass"
  end

  def test_unknown_xcode_skip_fails
    identifiers = phase_identifiers("MavioTests")
    cases = identifiers.map { |identifier| [identifier, "Passed"] }
    cases[10][1] = "Skipped"
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: xcode_results(cases)
    )

    refute status.success?
    assert_includes stderr, "unexpected skipped test"
  end

  def test_complete_xcode_execution_with_exact_allowed_skip_passes
    identifiers = phase_identifiers("MavioTests")
    skipped = identifiers.first
    cases = identifiers.map { |identifier| [identifier, identifier == skipped ? "Skipped" : "Passed"] }
    stdout, stderr, status, summary = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: xcode_results(cases),
      allow_skips: [skipped]
    )

    assert status.success?, stderr
    assert_includes stdout, "expected=1340 discovered=1340 executed=1340 passed=1339 skipped=1 failed=0"
    assert_equal 1_340, JSON.parse(summary).fetch("discovered")
  end

  def test_allowlisted_xcode_case_that_passed_fails
    identifiers = phase_identifiers("MavioTests")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      discovery: xcode_discovery(identifiers),
      results: xcode_results(identifiers.map { |identifier| [identifier, "Passed"] }),
      allow_skips: [identifiers.first]
    )

    refute status.success?
    assert_includes stderr, "allowed skip did not skip"
  end

  def test_incomplete_swiftpm_execution_fails
    identifiers = phase_identifiers("MavioNetwork")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioNetwork",
      discovery: swiftpm_discovery(identifiers),
      results: swiftpm_results(identifiers.drop(1).map { |identifier| [identifier, "passed"] })
    )

    refute status.success?
    assert_includes stderr, "did not execute discovered test"
    assert_includes stderr, identifiers.first
  end

  def test_forged_swiftpm_stdout_cannot_replace_missing_xunit_case
    identifiers = phase_identifiers("MavioNetwork")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioNetwork",
      discovery: swiftpm_discovery(identifiers),
      results: swiftpm_results(identifiers.drop(1).map { |identifier| [identifier, "passed"] }),
      log: "Test Case '#{identifiers.first}' passed.\n"
    )

    refute status.success?
    assert_includes stderr, "did not execute discovered test"
    assert_includes stderr, identifiers.first
  end

  def test_complete_swiftpm_execution_passes
    identifiers = phase_identifiers("MavioNetwork")
    stdout, stderr, status, summary = run_verifier(
      phase: "MavioNetwork",
      discovery: swiftpm_discovery(identifiers),
      results: swiftpm_results(identifiers.map { |identifier| [identifier, "passed"] })
    )

    assert status.success?, stderr
    assert_includes stdout, "expected=673 discovered=673 executed=673 passed=673 skipped=0 failed=0"
    assert_equal(
      {
        "phase" => "MavioNetwork",
        "kind" => "swiftpm",
        "expected" => 673,
        "discovered" => 673,
        "executed" => 673,
        "passed" => 673,
        "skipped" => 0,
        "failed" => 0,
        "skippedIdentifiers" => []
      },
      JSON.parse(summary)
    )
  end

  def test_failed_swiftpm_xunit_case_fails
    identifiers = phase_identifiers("MavioNetwork")
    cases = identifiers.map { |identifier| [identifier, "passed"] }
    cases[10][1] = "failed"
    _stdout, stderr, status, = run_verifier(
      phase: "MavioNetwork",
      discovery: swiftpm_discovery(identifiers),
      results: swiftpm_results(cases)
    )

    refute status.success?
    assert_includes stderr, "test did not pass"
  end

  def test_unknown_swiftpm_xunit_skip_fails
    identifiers = phase_identifiers("MavioNetwork")
    cases = identifiers.map { |identifier| [identifier, "passed"] }
    cases[10][1] = "skipped"
    _stdout, stderr, status, = run_verifier(
      phase: "MavioNetwork",
      discovery: swiftpm_discovery(identifiers),
      results: swiftpm_results(cases)
    )

    refute status.success?
    assert_includes stderr, "unexpected skipped test"
  end

  def test_discovery_only_requires_exact_inventory_count_and_target_for_every_phase
    PHASES.each_key do |phase|
      identifiers = phase_identifiers(phase)
      [
        ["one fewer", identifiers.drop(1), "discovery count mismatch"],
        ["one extra", identifiers + [extra_identifier(phase)], "discovery count mismatch"],
        ["wrong target", replace_first(identifiers, wrong_target_identifier(phase)), "unexpected discovery test target"],
        ["duplicate", identifiers[0...-1] + [identifiers.first], "duplicate discovery identifier"],
      ].each do |label, poisoned, diagnostic|
        _stdout, stderr, status, = run_verifier(
          phase: phase,
          discovery: discovery_for(phase, poisoned),
          discovery_only: true
        )
        refute status.success?, "#{phase} #{label} unexpectedly passed"
        assert_includes stderr, diagnostic, "#{phase} #{label}"
      end
    end
  end

  def test_fixed_inventory_schema_and_four_positive_counts_are_fail_closed
    poisons = {
      "missing" => [nil, "missing fixed inventory evidence"],
      "malformed" => ["{", "could not parse fixed inventory"],
      "wrong schema" => [inventory_json("schemaVersion" => 2), "schemaVersion must be 1"],
      "missing collection" => [
        inventory_json("collections" => inventory_collections.reject { |entry| entry["name"] == "MavioNetworkTests" }),
        "exactly one MavioNetworkTests collection"
      ],
      "duplicate collection" => [
        inventory_json("collections" => inventory_collections + [{ "name" => "MavioNetworkTests", "count" => 673 }]),
        "exactly one MavioNetworkTests collection"
      ],
      "string count" => [inventory_with_count("MavioNetworkTests", "673"), "positive integer"],
      "zero count" => [inventory_with_count("MavioNetworkTests", 0), "positive integer"],
      "negative count" => [inventory_with_count("MavioNetworkTests", -1), "positive integer"],
    }
    discovery = xcode_discovery(phase_identifiers("MavioTests"))

    poisons.each do |label, (inventory, diagnostic)|
      _stdout, stderr, status, = run_verifier(
        phase: "MavioTests",
        discovery: discovery,
        discovery_only: true,
        inventory: inventory
      )
      refute status.success?, "#{label} inventory unexpectedly passed"
      assert_includes stderr, diagnostic, label
    end
  end

  def test_phase_kind_mapping_cannot_be_overridden
    identifiers = phase_identifiers("MavioTests")
    _stdout, stderr, status, = run_verifier(
      phase: "MavioTests",
      kind: "swiftpm",
      discovery: swiftpm_discovery(identifiers),
      discovery_only: true
    )

    refute status.success?
    assert_includes stderr, "MavioTests requires kind=xcode"
  end

  private

  def run_verifier(phase:, discovery:, results: nil, kind: nil, log: nil, allow_skips: [],
                   discovery_only: false, inventory: inventory_json)
    Dir.mktmpdir("mavio-app-evidence-probe") do |root|
      scripts = File.join(root, "Scripts")
      docs = File.join(root, "docs")
      FileUtils.mkdir_p(scripts)
      FileUtils.mkdir_p(docs)
      script = File.join(scripts, "verify-app-unit-test-evidence.rb")
      FileUtils.cp(SCRIPT, script)
      inventory_path = File.join(docs, "app-automation-test-inventory.json")
      File.write(inventory_path, inventory) unless inventory.nil?
      actual_kind = kind || PHASES.fetch(phase).fetch(:kind)
      discovery_path = File.join(root, actual_kind == "xcode" ? "discovery.json" : "discovery.txt")
      results_path = File.join(root, actual_kind == "xcode" ? "results.json" : "results.xml")
      log_path = File.join(root, "stdout.log")
      summary_path = File.join(root, "summary.json")
      File.write(discovery_path, discovery)
      File.write(results_path, results) unless results.nil?
      File.write(log_path, log) unless log.nil?
      command = [
        RbConfig.ruby, script,
        "--kind", actual_kind,
        "--phase", phase,
        "--discovery", discovery_path,
        "--summary", summary_path
      ]
      if discovery_only
        command << "--discovery-only"
      else
        command.concat(["--results", results_path])
      end
      command.concat(["--log", log_path]) unless log.nil?
      allow_skips.each { |identifier| command.concat(["--allow-skip", identifier]) }
      stdout, stderr, status = Open3.capture3(*command)
      summary = File.file?(summary_path) ? File.read(summary_path) : nil
      [stdout, stderr, status, summary]
    end
  end

  def inventory_collections
    PHASES.values.map do |config|
      { "name" => config.fetch(:collection), "count" => config.fetch(:count) }
    end + [{ "name" => "MavioInteractionUITests", "count" => 8 }]
  end

  def inventory_json(overrides = {})
    JSON.generate(
      {
        "schemaVersion" => 1,
        "collections" => inventory_collections,
      }.merge(overrides)
    )
  end

  def inventory_with_count(name, count)
    collections = inventory_collections.map do |entry|
      entry["name"] == name ? entry.merge("count" => count) : entry
    end
    inventory_json("collections" => collections)
  end

  def phase_identifiers(phase)
    config = PHASES.fetch(phase)
    config.fetch(:count).times.map do |index|
      target = config.fetch(:targets).fetch(index % config.fetch(:targets).length)
      if config.fetch(:kind) == "xcode"
        "#{target}/GeneratedTests/test#{index}()"
      else
        "#{target}.GeneratedTests/test#{index}"
      end
    end
  end

  def extra_identifier(phase)
    config = PHASES.fetch(phase)
    target = config.fetch(:targets).first
    config.fetch(:kind) == "xcode" ? "#{target}/GeneratedTests/testExtra()" : "#{target}.GeneratedTests/testExtra"
  end

  def wrong_target_identifier(phase)
    PHASES.fetch(phase).fetch(:kind) == "xcode" ?
      "WrongTests/GeneratedTests/test0()" :
      "WrongTests.GeneratedTests/test0"
  end

  def replace_first(identifiers, replacement)
    [replacement] + identifiers.drop(1)
  end

  def discovery_for(phase, identifiers)
    PHASES.fetch(phase).fetch(:kind) == "xcode" ?
      xcode_discovery(identifiers) :
      swiftpm_discovery(identifiers)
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

  def swiftpm_discovery(identifiers)
    identifiers.join("\n") + "\n"
  end

  def swiftpm_results(test_cases)
    cases = test_cases.map do |identifier, result|
      test_class, test_name = identifier.split("/", 2)
      child =
        case result
        when "passed" then ""
        when "failed" then "<failure message=\"failed\"/>"
        when "skipped" then "<skipped/>"
        end
      "<testcase classname=\"#{test_class}\" name=\"#{test_name}\">#{child}</testcase>"
    end.join
    "<?xml version=\"1.0\"?><testsuites><testsuite>#{cases}</testsuite></testsuites>"
  end
end
