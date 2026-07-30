# frozen_string_literal: true

require "fileutils"
require "digest"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

VALIDATOR = File.expand_path("validate-app-automation-plan.rb", __dir__)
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
  paths = DISCOVERY_INPUT_PATTERNS.flat_map { |pattern| Dir.glob(File.join(root, pattern)) }
                                  .select { |path| File.file?(path) }
                                  .map { |path| path.delete_prefix("#{root}/") }
                                  .uniq
  pending = paths.select { |path| path.start_with?(".github/workflows/") }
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
      unless paths.include?(referenced_path)
        paths << referenced_path
        pending << referenced_path
      end
    end
  end
  paths.sort
end

def source_fingerprint(root)
  digest = Digest::SHA256.new
  fingerprinted_relative_paths(root).each do |relative_path|
    contents = File.binread(File.join(root, relative_path))
    digest << "#{relative_path.bytesize}:#{relative_path}#{contents.bytesize}:"
    digest << contents
  end
  digest.hexdigest
end

def write_fixture(root, test_action: true, ui_count: 8)
  FileUtils.mkdir_p(File.join(root, "docs"))
  FileUtils.mkdir_p(File.join(root, ".github/workflows"))
  FileUtils.mkdir_p(File.join(root, "Scripts"))
  FileUtils.mkdir_p(File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes"))
  FileUtils.mkdir_p(File.join(root, "MavioTests"))
  FileUtils.mkdir_p(File.join(root, "MavioInteractionUITests"))
  FileUtils.mkdir_p(File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests"))
  FileUtils.mkdir_p(File.join(root, "Packages/MavioTennisAnalysis/Tests/MavioTennisCoreTests"))
  FileUtils.mkdir_p(File.join(root, "Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests"))

  File.write(File.join(root, ".github/workflows/network-unit.yml"), "run: Scripts/run-network-unit-tests.sh\n")
  File.write(File.join(root, ".github/workflows/network-real-backend.yml"), "run: Scripts/run-cross-platform-network-tests.sh\n")
  File.write(File.join(root, "Scripts/run-network-unit-tests.sh"), "xcodebuild -only-testing:MavioTests/NetworkWiringTests\n")
  File.write(File.join(root, "Scripts/run-network-coverage.sh"), "xcodebuild -only-testing:MavioTests/NetworkWiringTests\n")
  File.write(File.join(root, "Scripts/run-real-backend-tests.sh"), "xcodebuild -only-testing:MavioTests/RealBackendLifecycleTests\n")
  File.write(File.join(root, "Scripts/run-cross-platform-network-tests.sh"), "Scripts/run-real-backend-tests.sh\n")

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

  test_action_xml = if test_action
    <<~XML
      <TestAction>
        <Testables>
          <TestableReference skipped = "NO">
            <BuildableReference BlueprintName = "MavioInteractionUITests" />
          </TestableReference>
        </Testables>
      </TestAction>
    XML
  else
    ""
  end
  File.write(
    File.join(root, "Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme"),
    <<~XML
      <Scheme>
        <BuildAction>
          <BuildableReference BlueprintName = "MavioInteractionUITests" />
        </BuildAction>
        #{test_action_xml}
      </Scheme>
    XML
  )

  File.write(
    File.join(root, "MavioInteractionUITests/InteractiveSwipeBackTests.swift"),
    <<~SWIFT
      import XCTest
      final class InteractiveSwipeBackTests: XCTestCase {
          func testLaunchesApp() {
              let app = XCUIApplication()
              app.launch()
          }
      }
    SWIFT
  )
  File.write(File.join(root, "MavioTests/AppTests.swift"), "final class AppTests {}\n")
  File.write(File.join(root, "Packages/MavioNetwork/Package.swift"), "// swift-tools-version: 6.0\n")
  File.write(File.join(root, "Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkTests.swift"), "final class NetworkTests {}\n")
  File.write(File.join(root, "Packages/MavioTennisAnalysis/Package.swift"), "// swift-tools-version: 6.0\n")
  File.write(File.join(root, "Packages/MavioTennisAnalysis/Tests/MavioTennisCoreTests/CoreTests.swift"), "final class CoreTests {}\n")
  File.write(File.join(root, "Tools/MavioBackendSmoke/Package.swift"), "// swift-tools-version: 6.0\n")
  File.write(File.join(root, "Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/SmokeTests.swift"), "final class SmokeTests {}\n")

  File.write(
    File.join(root, "docs/app-automation-test-plan.md"),
    <<~MARKDOWN
      # Inventory fixture

      Shared `Mavio.xcscheme` runs real `XCUIApplication` interaction tests.

      | 测试集合 | 类型 | 已发现测试 | CI |
      | --- | --- | ---: | --- |
      | `MavioTests` | unit | 1,337 | selected |
      | `MavioInteractionUITests` | UI | #{ui_count} | omitted |
      | `MavioNetworkTests` | package | 673 | full |
      | `MavioTennisAnalysis` | package | 29 | omitted |
      | `MavioBackendSmokeTests` | package | 27 | full |

      Machine-readable deterministic total: `canonicalDeterministicCount=2066`.
    MARKDOWN
  )
  File.write(
    File.join(root, "docs/app-automation-test-inventory.json"),
    JSON.pretty_generate(
      {
        "schemaVersion" => 1,
        "snapshotDate" => "2026-07-23",
        "toolchain" => "Xcode 26.6",
        "sourceFingerprint" => source_fingerprint(root),
        "xcodeDisabledTests" => 0,
        "canonicalDeterministicCount" => 2_066,
        "collections" => [
          { "name" => "MavioTests", "count" => 1_337 },
          { "name" => "MavioInteractionUITests", "count" => 8 },
          { "name" => "MavioNetworkTests", "count" => 673 },
          { "name" => "MavioTennisAnalysis", "count" => 29 },
          { "name" => "MavioBackendSmokeTests", "count" => 27 },
        ],
      }
    )
  )
end

def run_validator(root)
  stdout, stderr, status = Open3.capture3(
    RbConfig.ruby,
    "--disable=gems",
    VALIDATOR,
    "--root",
    root
  )
  [status, "#{stdout}\n#{stderr}"]
end

def fail_probe(message, output)
  warn "FAIL: #{message}"
  warn output
  exit 1
end

def assert_accept(root, message)
  status, output = run_validator(root)
  fail_probe(message, output) unless status.success?
end

def assert_reject(root, expected_diagnostic, message)
  status, output = run_validator(root)
  fail_probe(message, output) if status.success? || !output.include?(expected_diagnostic)
end

def with_fixture(**options)
  Dir.mktmpdir("mavio-plan-validator-test") do |root|
    write_fixture(root, **options)
    yield root
  end
end

def refresh_fixture_evidence(root)
  evidence_path = File.join(root, "docs/app-automation-test-inventory.json")
  evidence = JSON.parse(File.read(evidence_path))
  evidence["sourceFingerprint"] = source_fingerprint(root)
  File.write(evidence_path, JSON.pretty_generate(evidence))
end

with_fixture do |root|
  assert_accept(root, "validator must accept a repository fixture whose facts and inventory agree")
end

with_fixture do |root|
  File.write(File.join(root, "Mavio.xcodeproj/project.pbxproj"), "// target removed\n")
  assert_reject(root, "PBXNativeTarget", "validator must fail closed when the UI PBXNativeTarget is absent")
end

with_fixture(test_action: false) do |root|
  assert_reject(root, "TestAction", "validator must reject a UI target that is absent from the scheme TestAction")
end

with_fixture do |root|
  plan_path = File.join(root, "docs/app-automation-test-plan.md")
  plan = File.read(plan_path)
  plan.sub!(/^\| `MavioInteractionUITests`.*\n/, "MavioInteractionUITests appears only in prose.\n")
  File.write(plan_path, plan)
  assert_reject(
    root,
    "positive row",
    "validator must require an explicit positive inventory row"
  )
end

with_fixture do |root|
  File.write(
    File.join(root, "MavioInteractionUITests/InteractiveSwipeBackTests.swift"),
    <<~SWIFT
      import XCTest
      // This comment must not prove an XCUIApplication() test exists.
      final class InteractiveSwipeBackTests: XCTestCase {
          func helperOnly() {}
      }
    SWIFT
  )
  assert_reject(
    root,
    "interaction test method",
    "validator must reject comments that merely mention XCUIApplication()"
  )
end

with_fixture(ui_count: 7) do |root|
  assert_reject(
    root,
    "inventory count mismatch",
    "validator must reject a plan count that differs from structured evidence"
  )
end

with_fixture do |root|
  evidence_path = File.join(root, "docs/app-automation-test-inventory.json")
  evidence = JSON.parse(File.read(evidence_path))
  evidence["canonicalDeterministicCount"] = 1
  File.write(evidence_path, JSON.pretty_generate(evidence))
  assert_reject(
    root,
    "canonicalDeterministicCount mismatch",
    "validator must reject a deterministic total smaller than the non-UI collection sum"
  )
end

with_fixture do |root|
  evidence_path = File.join(root, "docs/app-automation-test-inventory.json")
  evidence = JSON.parse(File.read(evidence_path))
  evidence["canonicalDeterministicCount"] = "2066"
  File.write(evidence_path, JSON.pretty_generate(evidence))
  assert_reject(
    root,
    "canonicalDeterministicCount must be a nonnegative integer",
    "validator must reject a non-integer deterministic total"
  )
end

with_fixture do |root|
  plan_path = File.join(root, "docs/app-automation-test-plan.md")
  plan = File.read(plan_path).sub("canonicalDeterministicCount=2066", "canonicalDeterministicCount=1")
  File.write(plan_path, plan)
  assert_reject(
    root,
    "plan canonicalDeterministicCount mismatch",
    "validator must reject a plan total that differs from structured evidence"
  )
end

with_fixture do |root|
  source_path = File.join(root, "MavioTests/AppTests.swift")
  File.write(source_path, "#{File.read(source_path)}// newly added discovery input\n")
  assert_reject(
    root,
    "source fingerprint mismatch",
    "validator must reject changed test discovery inputs until evidence is refreshed"
  )
end

with_fixture do |root|
  File.write(File.join(root, "Scripts/run-app-unit-tests.sh"), "xcodebuild test\n")
  File.write(
    File.join(root, ".github/workflows/app-unit.yml"),
    "run: Scripts/run-app-unit-tests.sh\n"
  )
  assert_reject(
    root,
    "source fingerprint mismatch",
    "validator must reject a new workflow and referenced runner until evidence is refreshed"
  )
end

with_fixture do |root|
  runner_path = File.join(root, "Scripts/run-app-unit-tests.sh")
  File.write(runner_path, "xcodebuild test\n")
  File.write(
    File.join(root, ".github/workflows/app-unit.yml"),
    "run: Scripts/run-app-unit-tests.sh\n"
  )
  refresh_fixture_evidence(root)
  assert_accept(root, "validator must accept refreshed evidence for a new workflow and runner")

  File.write(runner_path, "xcodebuild test -only-testing:MavioTests/NewFilter\n")
  assert_reject(
    root,
    "source fingerprint mismatch",
    "validator must bind a workflow-referenced runner after evidence refresh"
  )
end

with_fixture do |root|
  File.write(File.join(root, "MavioTests/TestFixture.json"), "{\"fixture\":true}\n")
  assert_reject(
    root,
    "source fingerprint mismatch",
    "validator must reject a new non-Swift test input until evidence is refreshed"
  )
end

with_fixture do |root|
  FileUtils.mkdir_p(File.join(root, "TestPlans"))
  File.write(File.join(root, "TestPlans/AppAutomation.xctestplan"), "{\"configurations\":[]}\n")
  assert_reject(
    root,
    "source fingerprint mismatch",
    "validator must reject a new xctestplan until evidence is refreshed"
  )
end

puts "App automation plan validator probes passed."
