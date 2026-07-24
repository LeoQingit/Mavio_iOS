#!/usr/bin/env ruby
# frozen_string_literal: true

require "yaml"

CHECKOUT_ACTION = "actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5"
UPLOAD_ACTION = "actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02"
POLICY_COMMAND = "ruby Scripts/validate-app-automation-plan.rb"
RUNNER_COMMAND = "Scripts/run-app-ui-smoke.sh --output-dir artifacts/app-ui-smoke"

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

workflow_path = File.join(root, ".github/workflows/app-ui-smoke.yml")
unless File.file?(workflow_path)
  warn "App UI smoke workflow policy failed:"
  warn "- missing .github/workflows/app-ui-smoke.yml"
  exit 1
end

contents = File.read(workflow_path)
begin
  workflow = YAML.safe_load(
    contents,
    permitted_classes: [],
    permitted_symbols: [],
    aliases: true
  )
rescue Psych::Exception => error
  warn "App UI smoke workflow policy failed:"
  warn "- workflow YAML parse failure: #{error.message}"
  exit 1
end

errors = []
unless workflow.is_a?(Hash)
  errors << "workflow root must be a mapping"
  workflow = {}
end

triggers = workflow["on"] || workflow[true]
unless triggers.is_a?(Hash) && triggers.keys == ["pull_request"]
  errors << "workflow must trigger only on pull_request"
end
errors << "workflow permissions must be contents: read" unless workflow["permissions"] == { "contents" => "read" }
errors << "workflow must not declare environment variables" if workflow.key?("env")

jobs = workflow["jobs"]
unless jobs.is_a?(Hash)
  errors << "workflow jobs must be a mapping"
  jobs = {}
end
errors << "workflow must contain exactly the app-ui-smoke job" unless jobs.keys == ["app-ui-smoke"]

job = jobs["app-ui-smoke"]
unless job.is_a?(Hash)
  errors << "workflow is missing app-ui-smoke job"
  job = {}
end
errors << "app-ui-smoke name must remain App UI smoke gate" unless job["name"] == "App UI smoke gate"
errors << "app-ui-smoke must run on macos-latest" unless job["runs-on"] == "macos-latest"
errors << "app-ui-smoke timeout-minutes must be 15" unless job["timeout-minutes"] == 15
errors << "app-ui-smoke must not declare environment variables" if job.key?("env")
errors << "app-ui-smoke must not use continue-on-error" if job.key?("continue-on-error")
errors << "app-ui-smoke job must not use if" if job.key?("if")

steps = job["steps"]
unless steps.is_a?(Array)
  errors << "app-ui-smoke steps must be an array"
  steps = []
end
conditional_non_upload_step = steps.any? do |step|
  step.is_a?(Hash) &&
    !step["uses"].to_s.start_with?("actions/upload-artifact@") &&
    step.key?("if")
end
errors << "non-upload steps must not use if" if conditional_non_upload_step

checkout_steps = steps.select do |step|
  step.is_a?(Hash) && step["uses"].to_s.start_with?("actions/checkout@")
end
if checkout_steps.length != 1
  errors << "app-ui-smoke must have exactly one pinned checkout step"
else
  checkout = checkout_steps.fetch(0)
  errors << "checkout action pin is unexpected" unless checkout["uses"] == CHECKOUT_ACTION
  expected_checkout = {
    "submodules" => "recursive",
    "persist-credentials" => false,
  }
  errors << "checkout must use recursive submodules without credentials" unless checkout["with"] == expected_checkout
end

run_steps = steps.select { |step| step.is_a?(Hash) && step.key?("run") }
policy_steps = run_steps.select { |step| step["run"].to_s.strip == POLICY_COMMAND }
runner_steps = run_steps.select { |step| step["run"].to_s.strip == RUNNER_COMMAND }
unless policy_steps.length == 1
  errors << "app-ui-smoke must invoke the App automation policy validator exactly once"
end
unless runner_steps.length == 1
  errors << "app-ui-smoke must invoke the canonical UI smoke runner exactly once"
end

unexpected_commands = run_steps.map { |step| step["run"].to_s.strip } - [POLICY_COMMAND, RUNNER_COMMAND]
unless unexpected_commands.empty?
  errors << "app-ui-smoke contains non-canonical run commands: #{unexpected_commands.join(", ")}"
end
run_steps.each do |step|
  errors << "run steps must use a fail-closed shell" unless step["shell"] == "/bin/sh -e {0}"
  errors << "run steps must not declare environment variables" if step.key?("env")
  errors << "run steps must not use continue-on-error" if step.key?("continue-on-error")
end

upload_steps = steps.select do |step|
  step.is_a?(Hash) && step["uses"].to_s.start_with?("actions/upload-artifact@")
end
if upload_steps.length != 1
  errors << "app-ui-smoke must have exactly one pinned artifact upload"
else
  upload = upload_steps.fetch(0)
  errors << "artifact action pin is unexpected" unless upload["uses"] == UPLOAD_ACTION
  errors << "artifact upload must run under always()" unless upload["if"] == "always()"
  expected_upload = {
    "name" => "app-ui-smoke-evidence",
    "path" => "artifacts/app-ui-smoke",
    "if-no-files-found" => "error",
  }
  unless upload["with"] == expected_upload
    errors << "artifact upload must use the exact UI smoke directory and fail when files are missing"
  end
  errors << "artifact upload must not use continue-on-error" if upload.key?("continue-on-error")
end

uses_steps = steps.select { |step| step.is_a?(Hash) && step.key?("uses") }
allowed_actions = [CHECKOUT_ACTION, UPLOAD_ACTION]
unexpected_actions = uses_steps.map { |step| step["uses"].to_s } - allowed_actions
errors << "workflow contains unexpected actions: #{unexpected_actions.join(", ")}" unless unexpected_actions.empty?
errors << "workflow must contain exactly four steps" unless steps.length == 4

if contents.match?(/\b(?:xcodebuild|simctl)\b/)
  errors << "workflow must not invoke xcodebuild or simctl"
end
if contents.match?(/\$\{\{\s*secrets\./i) ||
   contents.match?(/MAVIO_(?:RUN_REAL_BACKEND|REAL_BACKEND|TEST_BASE_URL|TEST_VERIFICATION_CODE|RELEASE_GATE)/)
  errors << "workflow must not depend on backend environment or secrets"
end
if contents.match?(/\bretry\b/i) ||
   contents.match?(/retry-tests-on-failure|run-tests-until-failure|test-iterations/i)
  errors << "workflow must not enable retries"
end

if errors.empty?
  puts "App UI smoke workflow policy passed."
  exit 0
end

warn "App UI smoke workflow policy failed:"
errors.uniq.each { |error| warn "- #{error}" }
exit 1
