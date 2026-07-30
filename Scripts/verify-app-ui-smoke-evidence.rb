#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "optparse"
require "set"

TARGET = "MavioInteractionUITests"
REQUIRED_IDENTIFIERS = [
  "#{TARGET}/LoggedOutLaunchTests/testLoggedOutLaunchRemainsStableAfterRelaunch()",
  "#{TARGET}/AuthenticationSmokeTests/testFixedLocalAccountLogsInAndReachesHome()",
  "#{TARGET}/RegistrationResetSmokeTests/testRegistersLogsOutResetsPasswordAndLogsIn()",
].freeze

options = {}
OptionParser.new do |parser|
  parser.banner = "Usage: verify-app-ui-smoke-evidence.rb --discovery PATH --results PATH --output PATH"
  parser.on("--discovery PATH") { |value| options[:discovery] = value }
  parser.on("--results PATH") { |value| options[:results] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
end.parse!
abort "error: unexpected argument(s): #{ARGV.join(", ")}" unless ARGV.empty?

missing_options = %i[discovery results output].reject { |name| options[name] }
abort "error: missing option(s): #{missing_options.join(", ")}" unless missing_options.empty?

def require_evidence(path, label)
  abort "error: missing #{label} evidence: #{path}" unless File.file?(path)
  abort "error: empty #{label} evidence: #{path}" if File.zero?(path)
end

def unique_identifiers(identifiers, label)
  duplicates = identifiers.group_by(&:itself).select { |_identifier, values| values.length > 1 }.keys.sort
  abort "error: duplicate #{label} identifier(s): #{duplicates.join(", ")}" unless duplicates.empty?
  identifiers.to_set
end

def parse_discovery(path)
  document = JSON.parse(File.read(path, encoding: "UTF-8"))
  errors = document.fetch("errors", [])
  raise TypeError, "discovery errors must be an array" unless errors.is_a?(Array)
  abort "error: discovery contains enumeration errors: #{errors.inspect}" unless errors.empty?

  values = document.fetch("values")
  disabled = values.flat_map { |value| value.fetch("disabledTests") }
  abort "error: discovery contains disabled tests" unless disabled.empty?

  identifiers = values.flat_map { |value| value.fetch("enabledTests") }
                      .map { |test| test.fetch("identifier") }
  unique_identifiers(identifiers, "discovery")
rescue JSON::ParserError, KeyError, TypeError, NoMethodError => error
  abort "error: could not parse discovery evidence: #{error.message}"
end

def parse_results(path)
  document = JSON.parse(File.read(path, encoding: "UTF-8"))
  cases = []
  walk = lambda do |node, target, suite|
    next_target = target
    next_suite = suite
    case node.fetch("nodeType", nil)
    when "UI test bundle"
      next_target = node.fetch("name")
      next_suite = nil
    when "Test Suite"
      next_suite = node.fetch("name") if next_target
    when "Test Case"
      abort "error: result test case has no target/suite context: #{node.inspect}" unless target && suite
      cases << ["#{target}/#{suite}/#{node.fetch("name")}", node.fetch("result")]
    end
    Array(node["children"]).each { |child| walk.call(child, next_target, next_suite) }
  end
  document.fetch("testNodes").each { |node| walk.call(node, nil, nil) }
  cases
rescue JSON::ParserError, KeyError, TypeError, NoMethodError => error
  abort "error: could not parse results evidence: #{error.message}"
end

def validate_identifiers(identifiers, label)
  malformed = identifiers.reject do |identifier|
    identifier.is_a?(String) &&
      identifier.split("/").length == 3 &&
      identifier.split("/").none?(&:empty?)
  end
  abort "error: malformed #{label} identifier(s): #{malformed.join(", ")}" unless malformed.empty?

  unexpected_targets = identifiers.map { |identifier| identifier.split("/", 2).first }
                                  .reject { |target| target == TARGET }
                                  .uniq
                                  .sort
  unless unexpected_targets.empty?
    abort "error: unexpected #{label} test target(s): #{unexpected_targets.join(", ")}"
  end
end

require_evidence(options[:discovery], "discovery")
discovered = parse_discovery(options[:discovery])
abort "error: discovered zero tests" if discovered.empty?
validate_identifiers(discovered, "discovery")

missing_required = REQUIRED_IDENTIFIERS.to_set - discovered
unless missing_required.empty?
  abort "error: missing required smoke test(s): #{missing_required.to_a.sort.join(", ")}"
end

require_evidence(options[:results], "results")
result_cases = parse_results(options[:results])
abort "error: executed zero tests" if result_cases.empty?
result_identifiers = unique_identifiers(result_cases.map(&:first), "result")
validate_identifiers(result_identifiers, "result")

missing_results = discovered - result_identifiers
extra_results = result_identifiers - discovered
unless missing_results.empty?
  abort "error: did not execute discovered test(s): #{missing_results.to_a.sort.join(", ")}"
end
unless extra_results.empty?
  abort "error: executed undiscovered test(s): #{extra_results.to_a.sort.join(", ")}"
end

result_cases.each do |identifier, result|
  abort "error: test did not pass: #{identifier} result=#{result}" unless result == "Passed"
end

summary = {
  "schemaVersion" => 1,
  "target" => TARGET,
  "requiredIdentifiers" => REQUIRED_IDENTIFIERS.sort,
  "discovered" => discovered.length,
  "executed" => result_cases.length,
  "passed" => result_cases.length,
  "skipped" => 0,
  "failed" => 0,
  "unknown" => 0,
}
File.write(options[:output], JSON.pretty_generate(summary) + "\n")

puts "PASS #{TARGET} discovered=#{discovered.length} executed=#{result_cases.length} " \
     "passed=#{result_cases.length} skipped=0 failed=0 unknown=0"
