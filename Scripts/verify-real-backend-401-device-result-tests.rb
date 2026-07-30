#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
VERIFIER = File.join(ROOT, "Scripts/verify-real-backend-401-device-result.rb")
SUITE = "RealBackendSessionUITests"
TEST = "testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()"

def run_verifier(result)
  Open3.capture3("ruby", VERIFIER, stdin_data: JSON.generate(result))
end

def result_tree(suite_result:, test_result:, include_test: true)
  children = []
  if include_test
    children << {
      "nodeType" => "Test Case",
      "name" => TEST,
      "result" => test_result
    }
  end
  {
    "testNodes" => [{
      "nodeType" => "Test Suite",
      "name" => SUITE,
      "result" => suite_result,
      "children" => children
    }]
  }
end

abort "missing physical-device 401 result verifier" unless File.file?(VERIFIER)

_stdout, stderr, status = run_verifier(result_tree(suite_result: "Passed", test_result: "Passed"))
abort "verifier rejected a passing result: #{stderr}" unless status.success?

_stdout, stderr, status = run_verifier(result_tree(suite_result: "Failed", test_result: "Passed"))
abort "verifier accepted a failed suite" if status.success?
abort "verifier did not report the failed suite" unless stderr.include?("suite did not pass")

_stdout, stderr, status = run_verifier(result_tree(suite_result: "Passed", test_result: "Skipped"))
abort "verifier accepted a skipped test" if status.success?
abort "verifier did not report the skipped test" unless stderr.include?("test did not pass")

_stdout, stderr, status = run_verifier(
  result_tree(suite_result: "Passed", test_result: "Passed", include_test: false)
)
abort "verifier accepted a missing test" if status.success?
abort "verifier did not report the missing test" unless stderr.include?("did not contain the required test")

puts "verify-real-backend-401-device-result tests: PASS"
