#!/usr/bin/env ruby
# frozen_string_literal: true

require "yaml"

CHECKOUT_ACTION = "actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5"
UPLOAD_ACTION = "actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02"
EXPECTED_JOBS = {
  "app-unit" => {
    "context" => "App deterministic unit gate",
    "runner" => "Scripts/run-app-unit-tests.sh",
    "logEnvironment" => "MAVIO_APP_TEST_LOG_DIR",
    "logDirectory" => "${{ github.workspace }}/.app-test-logs/unit-ci",
    "artifactPath" => ".app-test-logs/unit-ci/**",
  },
  "app-coverage" => {
    "context" => "App coverage baseline",
    "runner" => "Scripts/run-app-coverage.sh",
    "logEnvironment" => "MAVIO_APP_COVERAGE_LOG_DIR",
    "logDirectory" => "${{ github.workspace }}/.app-test-logs/coverage-ci",
    "artifactPath" => ".app-test-logs/coverage-ci/**",
  },
}.freeze

root = File.expand_path("..", __dir__)
until ARGV.empty?
  option = ARGV.shift
  case option
  when "--root"
    value = ARGV.shift
    abort "error: --root requires a path" unless value
    root = File.expand_path(value)
  else
    abort "error: unknown option #{option}"
  end
end

workflow_path = File.join(root, ".github/workflows/app-unit.yml")
unless File.file?(workflow_path)
  warn "App unit workflow policy failed:"
  warn "- missing .github/workflows/app-unit.yml"
  exit 1
end

contents = File.read(workflow_path)
begin
  workflow = YAML.safe_load(contents, permitted_classes: [], permitted_symbols: [], aliases: true)
rescue Psych::Exception => error
  warn "App unit workflow policy failed:"
  warn "- workflow YAML parse failure: #{error.message}"
  exit 1
end

errors = []
unless workflow.is_a?(Hash)
  errors << "workflow root must be a mapping"
  workflow = {}
end

triggers = workflow["on"] || workflow[true]
unless triggers.is_a?(Hash)
  errors << "workflow must declare pull_request, push, and workflow_dispatch triggers"
  triggers = {}
end
%w[pull_request push workflow_dispatch].each do |trigger|
  errors << "workflow is missing #{trigger} trigger" unless triggers.key?(trigger)
end
%w[pull_request push].each do |trigger|
  configuration = triggers[trigger]
  next unless configuration.is_a?(Hash)
  errors << "#{trigger} must not use paths or paths-ignore filters" if configuration.key?("paths") || configuration.key?("paths-ignore")
end
push_configuration = triggers["push"]
unless push_configuration.is_a?(Hash) && push_configuration["branches"] == ["main"]
  errors << "push trigger must cover main"
end

permissions = workflow["permissions"]
errors << "workflow permissions must be contents: read" unless permissions == { "contents" => "read" }

jobs = workflow["jobs"]
unless jobs.is_a?(Hash)
  errors << "workflow jobs must be a mapping"
  jobs = {}
end
unless jobs.keys.sort == EXPECTED_JOBS.keys.sort
  errors << "workflow must contain exactly app-unit and app-coverage jobs"
end

EXPECTED_JOBS.each do |job_name, policy|
  job = jobs[job_name]
  unless job.is_a?(Hash)
    errors << "workflow is missing #{job_name} job"
    next
  end
  errors << "#{job_name} name must remain #{policy.fetch("context")}" unless job["name"] == policy.fetch("context")
  errors << "#{job_name} must run on macos-latest" unless job["runs-on"] == "macos-latest"
  timeout = job["timeout-minutes"]
  errors << "#{job_name} must declare a positive timeout-minutes" unless timeout.is_a?(Integer) && timeout.positive?
  errors << "#{job_name} must not use continue-on-error" if job.key?("continue-on-error")

  steps = job["steps"]
  unless steps.is_a?(Array)
    errors << "#{job_name} steps must be an array"
    next
  end

  checkout_steps = steps.select { |step| step.is_a?(Hash) && step["uses"].to_s.start_with?("actions/checkout@") }
  if checkout_steps.length != 1
    errors << "#{job_name} must have exactly one pinned checkout step"
  else
    checkout = checkout_steps.fetch(0)
    errors << "#{job_name} checkout action pin is unexpected" unless checkout["uses"] == CHECKOUT_ACTION
    checkout_with = checkout["with"]
    unless checkout_with.is_a?(Hash) && checkout_with["submodules"] == "recursive" && checkout_with["persist-credentials"] == false
      errors << "#{job_name} checkout must use recursive submodules and disable credential persistence"
    end
  end

  run_steps = steps.select { |step| step.is_a?(Hash) && step.key?("run") }
  runner_steps = run_steps.select { |step| step["run"].to_s.strip == policy.fetch("runner") }
  if runner_steps.length != 1
    errors << "#{job_name} must invoke #{policy.fetch("runner")} exactly once"
  else
    runner_step = runner_steps.fetch(0)
    errors << "#{job_name} runner shell must fail closed" unless runner_step["shell"] == "/bin/sh -e {0}"
    errors << "#{job_name} runner must not use continue-on-error" if runner_step.key?("continue-on-error")
    environment = runner_step["env"]
    expected_environment = { policy.fetch("logEnvironment") => policy.fetch("logDirectory") }
    errors << "#{job_name} runner must set only its deterministic log directory" unless environment == expected_environment
  end

  allowed_commands = [policy.fetch("runner")]
  if job_name == "app-unit"
    allowed_commands << "/usr/bin/ruby --disable=gems Scripts/validate-app-unit-workflow.rb"
  end
  unexpected_commands = run_steps.map { |step| step["run"].to_s.strip }.reject { |command| allowed_commands.include?(command) }
  errors << "#{job_name} contains non-canonical run commands: #{unexpected_commands.join(", ")}" unless unexpected_commands.empty?

  upload_steps = steps.select { |step| step.is_a?(Hash) && step["uses"].to_s.start_with?("actions/upload-artifact@") }
  if upload_steps.length != 1
    errors << "#{job_name} must have exactly one fail-closed artifact upload"
  else
    upload = upload_steps.fetch(0)
    errors << "#{job_name} artifact action pin is unexpected" unless upload["uses"] == UPLOAD_ACTION
    errors << "#{job_name} artifact upload must run under always()" unless upload["if"] == "always()"
    upload_with = upload["with"]
    unless upload_with.is_a?(Hash) &&
           upload_with["path"] == policy.fetch("artifactPath") &&
           upload_with["if-no-files-found"] == "error" &&
           upload_with["name"].is_a?(String) &&
           !upload_with["name"].empty?
      errors << "#{job_name} artifact upload must retain its exact log tree and fail when files are missing"
    end
  end
end

if contents.match?(/\$\{\{\s*secrets\./i) ||
   contents.match?(/MAVIO_(?:RUN_REAL_BACKEND|REAL_BACKEND|TEST_BASE_URL|TEST_VERIFICATION_CODE|RELEASE_GATE)/)
  errors << "workflow must not depend on secrets or live-backend environment"
end
if contents.match?(/\b(?:xcodebuild|swift\s+test)\b/)
  errors << "workflow must delegate test execution to canonical local runners"
end
if contents.match?(/\|\|\s*true/) || contents.match?(/^\s*continue-on-error:\s*true\s*$/)
  errors << "workflow must not mask runner or artifact failures"
end

if errors.empty?
  puts "App unit workflow policy passed."
  exit 0
end

warn "App unit workflow policy failed:"
errors.uniq.each { |error| warn "- #{error}" }
exit 1
