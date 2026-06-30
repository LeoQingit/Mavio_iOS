#!/usr/bin/env ruby
# frozen_string_literal: true

require "yaml"

ROOT = File.expand_path("..", __dir__)

def workflow(path)
  YAML.load_file(File.join(ROOT, path))
end

def fetch_path(object, *keys)
  keys.reduce(object) do |current, key|
    current.fetch(key)
  end
end

def assert(condition, message)
  return if condition

  warn "error: #{message}"
  exit 1
end

def checkout_step(steps, name)
  steps.find { |step| step["name"] == name }
end

def step_index(steps, name)
  steps.index { |step| step["name"] == name }
end

unit = workflow(".github/workflows/network-unit.yml")
unit_triggers = unit["on"] || unit[true]
unit_pull_request = unit_triggers.fetch("pull_request")
assert(!unit_pull_request.is_a?(Hash) || !unit_pull_request.key?("paths"),
       "network-unit.yml pull_request trigger must not use paths when its jobs are required checks")
android_steps = fetch_path(unit, "jobs", "android-unit", "steps")
unit_validation = checkout_step(android_steps, "Validate Android CI repository configuration")
unit_checkout = checkout_step(android_steps, "Checkout Android repo")
unit_run = checkout_step(android_steps, "Run Android JVM network tests")
unit_validation_index = step_index(android_steps, "Validate Android CI repository configuration")
unit_checkout_index = step_index(android_steps, "Checkout Android repo")

assert(unit_validation, "network-unit.yml must validate Android CI configuration")
assert(android_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-unit.yml must checkout the Android repo exactly once")
assert(unit_validation_index && unit_checkout_index && unit_validation_index < unit_checkout_index,
       "network-unit.yml must validate Android CI configuration before checkout")
assert(unit_validation.dig("env", "MAVIO_ANDROID_REPOSITORY") == "${{ vars.MAVIO_ANDROID_REPOSITORY }}",
       "network-unit.yml must validate MAVIO_ANDROID_REPOSITORY")
assert(unit_validation.dig("env", "MAVIO_ANDROID_REF") == "${{ vars.MAVIO_ANDROID_REF }}",
       "network-unit.yml must validate MAVIO_ANDROID_REF")
assert(unit_validation.fetch("run").include?("MAVIO_ANDROID_REF"),
       "network-unit.yml validation must fail closed when MAVIO_ANDROID_REF is missing")
assert(unit_validation.fetch("run").include?("^[0-9a-fA-F]{40}$"),
       "network-unit.yml must require MAVIO_ANDROID_REF to be a full 40-character SHA")
assert(unit_checkout.dig("with", "ref") == "${{ vars.MAVIO_ANDROID_REF }}",
       "network-unit.yml Android checkout must use the pinned MAVIO_ANDROID_REF")
assert(unit_checkout.dig("with", "submodules") == "recursive",
       "network-unit.yml Android checkout must fetch submodules recursively")
assert(!unit_checkout.key?("if"), "network-unit.yml Android checkout must not be conditionally skipped")
assert(unit_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-unit.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")

real_backend = workflow(".github/workflows/network-real-backend.yml")
real_steps = fetch_path(real_backend, "jobs", "real-backend", "steps")
real_validation = checkout_step(real_steps, "Validate Android CI repository configuration")
real_checkout = checkout_step(real_steps, "Checkout Android repo")
real_run = checkout_step(real_steps, "Run synchronized real backend tests")
real_validation_index = step_index(real_steps, "Validate Android CI repository configuration")
real_checkout_index = step_index(real_steps, "Checkout Android repo")

assert(real_validation, "network-real-backend.yml must validate Android CI configuration")
assert(real_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-real-backend.yml must checkout the Android repo exactly once")
assert(real_validation_index && real_checkout_index && real_validation_index < real_checkout_index,
       "network-real-backend.yml must validate Android CI configuration before checkout")
assert(real_validation.dig("env", "MAVIO_ANDROID_REPOSITORY") == "${{ vars.MAVIO_ANDROID_REPOSITORY }}",
       "network-real-backend.yml must validate MAVIO_ANDROID_REPOSITORY")
assert(real_validation.dig("env", "MAVIO_ANDROID_REF") == "${{ vars.MAVIO_ANDROID_REF }}",
       "network-real-backend.yml must validate MAVIO_ANDROID_REF")
assert(real_validation.fetch("run").include?("MAVIO_ANDROID_REF"),
       "network-real-backend.yml validation must fail closed when MAVIO_ANDROID_REF is missing")
assert(real_validation.fetch("run").include?("^[0-9a-fA-F]{40}$"),
       "network-real-backend.yml must require MAVIO_ANDROID_REF to be a full 40-character SHA")
assert(!real_checkout.key?("if"), "network-real-backend.yml Android checkout must not be conditionally skipped")
assert(real_checkout.dig("with", "ref") == "${{ vars.MAVIO_ANDROID_REF }}",
       "network-real-backend.yml Android checkout must use the pinned MAVIO_ANDROID_REF")
assert(real_checkout.dig("with", "submodules") == "recursive",
       "network-real-backend.yml Android checkout must fetch submodules recursively")
assert(real_run.dig("env", "MAVIO_SKIP_ANDROID") == "0",
       "network-real-backend.yml must not skip Android when required Android CI config is missing")
assert(real_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-real-backend.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")

puts "network CI configuration ok"
