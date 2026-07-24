#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "optparse"
require "rexml/document"
require "set"

PHASE_CONFIG = {
  "MavioTests" => {
    kind: "xcode",
    collection: "MavioTests",
    targets: %w[MavioTests],
  },
  "MavioNetwork" => {
    kind: "swiftpm",
    collection: "MavioNetworkTests",
    targets: %w[MavioNetworkTests],
  },
  "MavioTennisAnalysis" => {
    kind: "swiftpm",
    collection: "MavioTennisAnalysis",
    targets: %w[MavioTennisAudioTests MavioTennisCoreTests MavioVideoClipperTests],
  },
  "MavioBackendSmoke" => {
    kind: "swiftpm",
    collection: "MavioBackendSmokeTests",
    targets: %w[MavioBackendSmokeTests],
  },
}.freeze
INVENTORY_PATH = File.expand_path("../docs/app-automation-test-inventory.json", __dir__)

options = { allow_skips: [] }
OptionParser.new do |parser|
  parser.banner = "Usage: verify-app-unit-test-evidence.rb --kind xcode|swiftpm --phase NAME --discovery PATH [--discovery-only | --results PATH]"
  parser.on("--kind KIND", %w[xcode swiftpm]) { |value| options[:kind] = value }
  parser.on("--phase NAME") { |value| options[:phase] = value }
  parser.on("--discovery PATH") { |value| options[:discovery] = value }
  parser.on("--discovery-only") { options[:discovery_only] = true }
  parser.on("--results PATH") { |value| options[:results] = value }
  parser.on("--summary PATH") { |value| options[:summary] = value }
  parser.on("--log PATH") { |value| options[:log] = value }
  parser.on("--allow-skip IDENTIFIER") { |value| options[:allow_skips] << value }
end.parse!

required_options = %i[kind phase discovery]
required_options << :results unless options[:discovery_only]
missing_options = required_options.reject { |name| options[name] }
abort "error: missing option(s): #{missing_options.join(", ")}" unless missing_options.empty?
abort "error: --discovery-only cannot be combined with --results" if options[:discovery_only] && options[:results]

phase_config = PHASE_CONFIG[options[:phase]]
abort "error: unsupported phase: #{options[:phase]}" unless phase_config
unless options[:kind] == phase_config.fetch(:kind)
  abort "error: #{options[:phase]} requires kind=#{phase_config.fetch(:kind)}, got #{options[:kind]}"
end

def require_evidence(path, label)
  abort "error: missing #{label} evidence: #{path}" unless File.file?(path)
  abort "error: empty #{label} evidence: #{path}" if File.zero?(path)
end

def unique_identifiers(identifiers, label)
  duplicates = identifiers.group_by(&:itself).select { |_identifier, values| values.length > 1 }.keys.sort
  abort "error: duplicate #{label} identifier(s): #{duplicates.join(", ")}" unless duplicates.empty?
  identifiers.to_set
end

def expected_inventory_counts(path)
  require_evidence(path, "fixed inventory")
  document = JSON.parse(File.read(path, encoding: "UTF-8"))
  abort "error: fixed inventory must be a JSON object" unless document.is_a?(Hash)
  abort "error: fixed inventory schemaVersion must be 1" unless document["schemaVersion"] == 1
  collections = document["collections"]
  abort "error: fixed inventory collections must be an array" unless collections.is_a?(Array)

  PHASE_CONFIG.values.map { |config| config.fetch(:collection) }.uniq.to_h do |name|
    matches = collections.select { |collection| collection.is_a?(Hash) && collection["name"] == name }
    abort "error: fixed inventory must contain exactly one #{name} collection" unless matches.length == 1
    count = matches.first["count"]
    unless count.is_a?(Integer) && count.positive?
      abort "error: fixed inventory count for #{name} must be a positive integer"
    end
    [name, count]
  end
rescue JSON::ParserError => error
  abort "error: could not parse fixed inventory: #{error.message}"
end

def validate_test_targets(identifiers, kind, allowed_targets, label)
  actual_targets =
    identifiers.map do |identifier|
      kind == "xcode" ? identifier.split("/", 2).first : identifier.split(".", 2).first
    end.to_set
  unexpected = (actual_targets - allowed_targets.to_set).to_a.sort
  abort "error: unexpected #{label} test target(s): #{unexpected.join(", ")}" unless unexpected.empty?
end

def parse_xcode_discovery(path)
  document = JSON.parse(File.read(path, encoding: "UTF-8"))
  values = document.fetch("values")
  disabled = values.flat_map { |value| value.fetch("disabledTests") }
  abort "error: discovery contains disabled tests" unless disabled.empty?
  identifiers = values.flat_map { |value| value.fetch("enabledTests") }
                      .map { |test| test.fetch("identifier") }
  unique_identifiers(identifiers, "discovery")
rescue JSON::ParserError, KeyError, TypeError => error
  abort "error: could not parse xcode discovery evidence: #{error.message}"
end

def parse_xcode_results(path)
  document = JSON.parse(File.read(path, encoding: "UTF-8"))
  cases = []
  walk = lambda do |node, target, suite|
    next_target = target
    next_suite = suite
    case node.fetch("nodeType", nil)
    when "Unit test bundle", "UI test bundle"
      next_target = node.fetch("name")
      next_suite = nil
    when "Test Suite"
      next_suite = node.fetch("name") if next_target
    when "Test Case"
      abort "error: xcode result test case has no target/suite context: #{node.inspect}" unless target && suite
      cases << ["#{target}/#{suite}/#{node.fetch("name")}", node.fetch("result")]
    end
    Array(node["children"]).each { |child| walk.call(child, next_target, next_suite) }
  end
  document.fetch("testNodes").each { |node| walk.call(node, nil, nil) }
  cases
rescue JSON::ParserError, KeyError, TypeError => error
  abort "error: could not parse xcode results evidence: #{error.message}"
end

def parse_swiftpm_discovery(path)
  identifiers = File.readlines(path, encoding: "UTF-8", chomp: true)
                    .map(&:strip)
                    .reject(&:empty?)
  malformed = identifiers.reject { |identifier| identifier.match?(/\A[^.\s]+\.[^\/\s]+\/[^\/\s]+\z/) }
  abort "error: malformed SwiftPM discovery identifier(s): #{malformed.join(", ")}" unless malformed.empty?
  unique_identifiers(identifiers, "discovery")
end

def parse_swiftpm_results(path)
  cases = []
  document = REXML::Document.new(File.read(path, encoding: "UTF-8"))
  REXML::XPath.each(document, "//testcase") do |testcase|
    test_class = testcase.attributes["classname"]
    test_name = testcase.attributes["name"]
    abort "error: SwiftPM xUnit testcase missing classname/name" if test_class.to_s.empty? || test_name.to_s.empty?
    result =
      if testcase.elements["failure"] || testcase.elements["error"]
        "Failed"
      elsif testcase.elements["skipped"]
        "Skipped"
      else
        "Passed"
      end
    cases << ["#{test_class}/#{test_name}", result]
  end
  cases
rescue REXML::ParseException => error
  abort "error: could not parse SwiftPM xUnit results evidence: #{error.message}"
end

require_evidence(options[:discovery], "discovery")
expected_count = expected_inventory_counts(INVENTORY_PATH).fetch(phase_config.fetch(:collection))
discovered =
  case options[:kind]
  when "xcode" then parse_xcode_discovery(options[:discovery])
  when "swiftpm" then parse_swiftpm_discovery(options[:discovery])
  end

abort "error: #{options[:phase]} discovered zero tests" if discovered.empty?
validate_test_targets(discovered, options[:kind], phase_config.fetch(:targets), "discovery")
unless discovered.length == expected_count
  abort "error: #{options[:phase]} discovery count mismatch: expected=#{expected_count} actual=#{discovered.length}"
end

if options[:discovery_only]
  puts "PASS #{options[:phase]} discovery expected=#{expected_count} actual=#{discovered.length}"
  exit 0
end

require_evidence(options[:results], "results")
result_cases =
  case options[:kind]
  when "xcode" then parse_xcode_results(options[:results])
  when "swiftpm" then parse_swiftpm_results(options[:results])
  end
abort "error: #{options[:phase]} executed zero tests" if result_cases.empty?

result_identifiers = unique_identifiers(result_cases.map(&:first), "result")
validate_test_targets(result_identifiers, options[:kind], phase_config.fetch(:targets), "result")
missing = (discovered - result_identifiers).to_a.sort
extra = (result_identifiers - discovered).to_a.sort
abort "error: #{options[:phase]} did not execute discovered test(s): #{missing.join(", ")}" unless missing.empty?
abort "error: #{options[:phase]} executed undiscovered test(s): #{extra.join(", ")}" unless extra.empty?
unless result_identifiers.length == expected_count
  abort "error: #{options[:phase]} result count mismatch: expected=#{expected_count} actual=#{result_identifiers.length}"
end

allow_skips = unique_identifiers(options[:allow_skips], "allowed skip")
unknown_allowlist = (allow_skips - discovered).to_a.sort
abort "error: allowed skip identifier(s) were not discovered: #{unknown_allowlist.join(", ")}" unless unknown_allowlist.empty?

actual_skips = result_cases.select { |_identifier, result| result == "Skipped" }.map(&:first).to_set
unexpected_skips = (actual_skips - allow_skips).to_a.sort
missing_skips = (allow_skips - actual_skips).to_a.sort
abort "error: #{options[:phase]} unexpected skipped test(s): #{unexpected_skips.join(", ")}" unless unexpected_skips.empty?
abort "error: #{options[:phase]} allowed skip did not skip: #{missing_skips.join(", ")}" unless missing_skips.empty?

counts = { "Passed" => 0, "Skipped" => 0, "Failed" => 0 }
result_cases.each do |identifier, result|
  case result
  when "Passed"
    counts["Passed"] += 1
  when "Skipped"
    counts["Skipped"] += 1
  else
    counts["Failed"] += 1
    abort "error: #{options[:phase]} test did not pass: #{identifier} result=#{result}"
  end
end

if options[:summary]
  summary = {
    "phase" => options[:phase],
    "kind" => options[:kind],
    "expected" => expected_count,
    "discovered" => discovered.length,
    "executed" => result_cases.length,
    "passed" => counts["Passed"],
    "skipped" => counts["Skipped"],
    "failed" => counts["Failed"],
    "skippedIdentifiers" => result_cases.select { |_identifier, result| result == "Skipped" }.map(&:first).sort
  }
  File.write(options[:summary], JSON.pretty_generate(summary) + "\n")
end

puts "PASS #{options[:phase]} expected=#{expected_count} discovered=#{discovered.length} executed=#{result_cases.length} " \
     "passed=#{counts["Passed"]} skipped=#{counts["Skipped"]} failed=#{counts["Failed"]}"
