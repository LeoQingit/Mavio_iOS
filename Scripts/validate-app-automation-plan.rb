# frozen_string_literal: true

require "digest"
require "json"

DISCOVERY_INPUT_PATTERNS = [
  "Mavio.xcodeproj/project.pbxproj",
  "Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme",
  "**/*.xctestplan",
  ".github/workflows/**/*",
  "MavioTests/**/*",
  "MavioInteractionUITests/**/*",
  "Packages/MavioNetwork/Package.swift",
  "Packages/MavioNetwork/Tests/**/*",
  "Packages/MavioTennisAnalysis/Package.swift",
  "Packages/MavioTennisAnalysis/Tests/**/*",
  "Tools/MavioBackendSmoke/Package.swift",
  "Tools/MavioBackendSmoke/Tests/**/*",
].freeze
FINGERPRINT_EXCLUDED_SCRIPTS = %w[
  Scripts/validate-app-automation-plan.rb
  Scripts/validate-app-automation-plan-tests.rb
].freeze

def fingerprinted_relative_paths(root)
  relative_paths = DISCOVERY_INPUT_PATTERNS.flat_map { |pattern| Dir.glob(File.join(root, pattern)) }
                                            .select { |path| File.file?(path) }
                                            .map { |path| path.delete_prefix("#{root}/") }
                                            .uniq
  pending = relative_paths.select { |path| path.start_with?(".github/workflows/") }
  inspected = {}
  until pending.empty?
    relative_path = pending.shift
    next if inspected[relative_path]
    inspected[relative_path] = true
    contents = File.binread(File.join(root, relative_path)).force_encoding("UTF-8").scrub
    contents.scan(%r{(?:^|[^A-Za-z0-9_.-])(Scripts/[A-Za-z0-9_./-]+)}) do |match|
      referenced_path = match.first
      next if referenced_path.split("/").include?("..")
      next if FINGERPRINT_EXCLUDED_SCRIPTS.include?(referenced_path)
      next unless File.file?(File.join(root, referenced_path))
      unless relative_paths.include?(referenced_path)
        relative_paths << referenced_path
        pending << referenced_path
      end
    end
  end
  relative_paths.sort
end

def discovery_source_fingerprint(root)
  digest = Digest::SHA256.new
  fingerprinted_relative_paths(root).each do |relative_path|
    contents = File.binread(File.join(root, relative_path))
    digest << "#{relative_path.bytesize}:#{relative_path}#{contents.bytesize}:"
    digest << contents
  end
  digest.hexdigest
end

root = File.expand_path("..", __dir__)
evidence_override = nil
until ARGV.empty?
  option = ARGV.shift
  case option
  when "--root"
    value = ARGV.shift
    abort "error: --root requires a path" unless value
    root = File.expand_path(value)
  when "--evidence"
    value = ARGV.shift
    abort "error: --evidence requires a path" unless value
    evidence_override = value
  else
    abort "error: unknown option #{option}"
  end
end

plan_path = File.join(root, "docs/app-automation-test-plan.md")
evidence_path = evidence_override ? File.expand_path(evidence_override) : File.join(root, "docs/app-automation-test-inventory.json")
project_path = File.join(root, "Mavio.xcodeproj/project.pbxproj")
scheme_path = File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme")
ui_test_path = File.join(root, "MavioInteractionUITests/InteractiveSwipeBackTests.swift")

files = [plan_path, evidence_path, project_path, scheme_path, ui_test_path]
missing = files.reject { |path| File.file?(path) }
unless missing.empty?
  warn "App automation plan consistency check failed:"
  missing.each { |path| warn "- missing repository input: #{path.delete_prefix("#{root}/")}" }
  exit 1
end

plan = File.read(plan_path)
begin
  evidence = JSON.parse(File.read(evidence_path))
rescue JSON::ParserError => error
  warn "App automation plan consistency check failed:"
  warn "- invalid structured inventory evidence: #{error.message}"
  exit 1
end
project = File.read(project_path)
scheme = File.read(scheme_path)
ui_test = File.read(ui_test_path)

target = "MavioInteractionUITests"
target_marker = Regexp.new("/\\* #{Regexp.escape(target)} \\*/\\s*=\\s*\\{")
target_starts = project.to_enum(:scan, target_marker)
                       .map { Regexp.last_match.begin(0) }
target_blocks = target_starts.each_with_object([]) do |start, blocks|
  finish = project.index(/^\s*\};\s*$/, start)
  blocks << project[start..finish] if finish
end
target_block = target_blocks.find { |block| block.include?("isa = PBXNativeTarget;") }
ui_target_exists = target_block&.include?("isa = PBXNativeTarget;") &&
                   target_block.include?(%(name = #{target};)) &&
                   target_block.include?(%(productType = "com.apple.product-type.bundle.ui-testing";))
test_action = scheme[%r{<TestAction\b.*?</TestAction>}m]
shared_scheme_includes_target = test_action&.include?(%(BlueprintName = "#{target}"))
ui_test_code = ui_test.gsub(%r{/\*.*?\*/}m, "")
                      .lines
                      .map { |line| line.sub(%r{//.*$}, "") }
                      .join
interaction_test_exists = ui_test_code.match?(/\bXCUIApplication\s*\(\s*\)/) &&
                          ui_test_code.match?(/\bfunc\s+test[A-Za-z0-9_]*\s*\(/)

errors = []
errors << "project must declare #{target} as a UI-testing PBXNativeTarget" unless ui_target_exists
errors << "shared Mavio.xcscheme TestAction must include #{target}" unless shared_scheme_includes_target
errors << "#{target} source must contain an XCUIApplication() interaction test method" unless interaction_test_exists

errors << "plan must record the shared Mavio.xcscheme" unless plan.include?("Mavio.xcscheme")
errors << "plan must record the existing XCUIApplication interaction coverage" unless plan.include?("XCUIApplication")
errors << "plan must reuse #{target}, not propose a duplicate MavioAppUITests target" if plan.include?("MavioAppUITests")

expected_collections = %w[
  MavioTests
  MavioInteractionUITests
  MavioNetworkTests
  MavioTennisAnalysis
  MavioBackendSmokeTests
]
deterministic_collections = %w[
  MavioTests
  MavioNetworkTests
  MavioTennisAnalysis
  MavioBackendSmokeTests
]

errors << "inventory evidence schemaVersion must be 1" unless evidence["schemaVersion"] == 1
unless evidence["snapshotDate"].is_a?(String) && evidence["snapshotDate"].match?(/\A\d{4}-\d{2}-\d{2}\z/)
  errors << "inventory evidence must record an ISO snapshotDate"
end
unless evidence["toolchain"].is_a?(String) && !evidence["toolchain"].strip.empty?
  errors << "inventory evidence must record the discovery toolchain"
end
evidence_fingerprint = evidence["sourceFingerprint"]
current_fingerprint = discovery_source_fingerprint(root)
unless evidence_fingerprint.is_a?(String) && evidence_fingerprint.match?(/\A[0-9a-f]{64}\z/)
  errors << "inventory evidence must record a SHA-256 sourceFingerprint"
end
if evidence_fingerprint != current_fingerprint
  errors << "source fingerprint mismatch: evidence=#{evidence_fingerprint.inspect}, current=#{current_fingerprint}; rerun structured discovery and refresh evidence"
end
unless evidence["xcodeDisabledTests"] == 0
  errors << "inventory evidence xcodeDisabledTests must record the discovered value 0"
end

evidence_collections = evidence["collections"]
unless evidence_collections.is_a?(Array)
  errors << "inventory evidence collections must be an array"
  evidence_collections = []
end

plan_inventory_rows = Hash.new { |hash, key| hash[key] = [] }
evidence_counts = {}
plan.each_line do |line|
  cells = line.strip.split("|", -1)[1...-1]&.map(&:strip)
  next unless cells&.length.to_i >= 3
  match = cells.first.match(/\A`([^`]+)`/)
  next unless match
  plan_inventory_rows[match[1]] << cells
end

expected_collections.each do |name|
  matching_evidence = evidence_collections.select { |collection| collection.is_a?(Hash) && collection["name"] == name }
  if matching_evidence.length != 1
    errors << "inventory evidence must contain exactly one #{name} collection"
    next
  end

  evidence_count = matching_evidence.first["count"]
  unless evidence_count.is_a?(Integer) && evidence_count >= 0
    errors << "inventory evidence count for #{name} must be a nonnegative integer"
    next
  end
  evidence_counts[name] = evidence_count

  rows = plan_inventory_rows[name]
  if rows.length != 1
    errors << "plan inventory must contain exactly one positive row for #{name}"
    next
  end

  plan_count_text = rows.first[2].delete(",")
  unless plan_count_text.match?(/\A\d+\z/) && plan_count_text.to_i == evidence_count
    errors << "inventory count mismatch for #{name}: plan=#{rows.first[2].inspect}, evidence=#{evidence_count}"
  end
end

deterministic_total = evidence["canonicalDeterministicCount"]
unless deterministic_total.is_a?(Integer) && deterministic_total >= 0
  errors << "inventory evidence canonicalDeterministicCount must be a nonnegative integer"
end
if deterministic_total.is_a?(Integer) &&
   deterministic_collections.all? { |name| evidence_counts.key?(name) }
  expected_total = deterministic_collections.sum { |name| evidence_counts.fetch(name) }
  unless deterministic_total == expected_total
    errors << "canonicalDeterministicCount mismatch: evidence=#{deterministic_total}, collections=#{expected_total}"
  end
end

plan_total_matches = plan.scan(/`canonicalDeterministicCount=([0-9][0-9,]*)`/)
if plan_total_matches.length != 1
  errors << "plan must record exactly one canonicalDeterministicCount"
elsif deterministic_total.is_a?(Integer)
  plan_total = plan_total_matches.first.first.delete(",").to_i
  unless plan_total == deterministic_total
    errors << "plan canonicalDeterministicCount mismatch: plan=#{plan_total}, evidence=#{deterministic_total}"
  end
end

if errors.empty?
  puts "App automation plan is consistent with the repository UI-test target."
  exit 0
end

warn "App automation plan consistency check failed:"
errors.each { |error| warn "- #{error}" }
exit 1
