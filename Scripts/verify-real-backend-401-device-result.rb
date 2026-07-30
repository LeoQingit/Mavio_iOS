#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"

required_suite = "RealBackendSessionUITests"
required_test = "testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()"
suite_passed = false
test_passed = false

walk = lambda do |node, current_suite|
  next_suite = current_suite
  if node["nodeType"] == "Test Suite" && node["name"] == required_suite
    abort "error: physical 401 suite did not pass: #{node["result"]}" unless node["result"] == "Passed"

    suite_passed = true
    next_suite = required_suite
  elsif node["nodeType"] == "Test Case" &&
        current_suite == required_suite &&
        node["name"] == required_test
    abort "error: physical 401 test did not pass: #{node["result"]}" unless node["result"] == "Passed"

    test_passed = true
  end
  Array(node["children"]).each { |child| walk.call(child, next_suite) }
end

Array(JSON.parse($stdin.read)["testNodes"]).each { |node| walk.call(node, nil) }
abort "error: physical 401 result did not contain the required suite" unless suite_passed
abort "error: physical 401 result did not contain the required test" unless test_passed
