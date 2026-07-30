#!/usr/bin/env ruby
# frozen_string_literal: true

require "open3"

ROOT = File.expand_path("..", __dir__)
RUNNER = File.join(ROOT, "Scripts/run-real-backend-401-device-test.sh")

def assert(condition, message)
  abort(message) unless condition
end

assert(File.file?(RUNNER), "missing physical-device 401 runner")

body = File.read(RUNNER)
assert(body.include?('MAVIO_REAL_BACKEND_DEVICE_ID'),
       "runner must require an explicit physical-device identifier")
assert(body.include?("build-for-testing") && body.include?("test-without-building"),
       "runner must build a signed device test bundle before executing it")
assert(body.include?("MAVIO_RUN_REAL_BACKEND_TESTS") &&
       body.include?("MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"),
       "runner must inject the live-test gate and approved fixed-code opt-in into the xctestrun")
assert(body.include?("RealBackendSessionUITests/testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers"),
       "runner must select the physical 401 → loginRequired → re-login checkpoint")
assert(body.include?("xcresulttool get test-results tests"),
       "runner must validate the structured xcresult instead of trusting xcodebuild exit status")
assert(!body.include?("037941"),
       "runner must use the existing fixed-code opt-in rather than copying the code into command lines or artifacts")

stdout, stderr, status = Open3.capture3(
  {
    "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE" => "1"
  },
  "env",
  "-u", "MAVIO_REAL_BACKEND_DEVICE_ID",
  "bash",
  RUNNER
)
combined = "#{stdout}\n#{stderr}"
assert(!status.success?, "runner accepted a missing physical-device identifier")
assert(combined.include?("MAVIO_REAL_BACKEND_DEVICE_ID is required"),
       "runner did not explain how to select the physical device")

puts "run-real-backend-401-device tests: PASS"
