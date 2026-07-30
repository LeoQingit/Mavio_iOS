#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "yaml"

class ValidateAppUISmokeWorkflowTests < Minitest::Test
  VALIDATOR = File.expand_path("validate-app-ui-smoke-workflow.rb", __dir__)

  def setup
    @root = Dir.mktmpdir("mavio-app-ui-smoke-workflow")
    FileUtils.mkdir_p(File.join(@root, ".github/workflows"))
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_valid_thin_pull_request_workflow_passes
    write_workflow(valid_workflow)

    stdout, stderr, status = validate

    assert status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout, "App UI smoke workflow policy passed"
  end

  def test_missing_workflow_fails
    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "missing .github/workflows/app-ui-smoke.yml"
  end

  def test_malformed_workflow_fails
    write_workflow("on: [\n")

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "workflow YAML parse failure"
  end

  def test_timeout_must_be_exactly_fifteen_minutes
    workflow = parsed_valid_workflow
    workflow.fetch("jobs").fetch("app-ui-smoke")["timeout-minutes"] = 30
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "timeout-minutes must be 15"
  end

  def test_job_cannot_be_conditional
    workflow = parsed_valid_workflow
    workflow.fetch("jobs").fetch("app-ui-smoke")["if"] = false
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "app-ui-smoke job must not use if"
  end

  def test_checkout_policy_and_runner_steps_cannot_be_conditional
    3.times do |index|
      workflow = parsed_valid_workflow
      workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps").fetch(index)["if"] = false
      write_workflow_data(workflow)

      _stdout, stderr, status = validate

      refute status.success?, "step #{index} with if:false was accepted"
      assert_includes stderr, "non-upload steps must not use if"
    end
  end

  def test_missing_or_duplicate_runner_fails
    workflow = parsed_valid_workflow
    steps = workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps")
    runner = steps.find { |step| step["run"].to_s.start_with?("Scripts/run-app-ui-smoke.sh") }
    steps.delete(runner)
    write_workflow_data(workflow)

    _stdout, stderr, status = validate
    refute status.success?
    assert_includes stderr, "must invoke the canonical UI smoke runner exactly once"

    steps << runner << runner.dup
    write_workflow_data(workflow)
    _stdout, stderr, status = validate
    refute status.success?
    assert_includes stderr, "must invoke the canonical UI smoke runner exactly once"
  end

  def test_missing_policy_validator_fails
    workflow = parsed_valid_workflow
    steps = workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps")
    steps.reject! { |step| step["run"] == "ruby Scripts/validate-app-automation-plan.rb" }
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must invoke the App automation policy validator exactly once"
  end

  def test_extra_test_command_fails
    workflow = parsed_valid_workflow
    workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps").insert(
      3,
      {
        "name" => "Bypass runner",
        "shell" => "/bin/sh -e {0}",
        "run" => "xcodebuild test -scheme Mavio",
      }
    )
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "contains non-canonical run commands"
    assert_includes stderr, "must not invoke xcodebuild or simctl"
  end

  def test_upload_must_be_always_and_exact_artifact
    workflow = parsed_valid_workflow
    upload = upload_step(workflow)
    upload["if"] = "success()"
    upload.fetch("with")["path"] = "artifacts/**"
    upload.fetch("with")["if-no-files-found"] = "ignore"
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "artifact upload must run under always()"
    assert_includes stderr, "artifact upload must use the exact UI smoke directory"
  end

  def test_checkout_and_upload_must_each_exist_once
    workflow = parsed_valid_workflow
    steps = workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps")
    steps.reject! { |step| step["uses"].to_s.start_with?("actions/checkout@") }
    steps << upload_step(workflow).dup
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must have exactly one pinned checkout step"
    assert_includes stderr, "must have exactly one pinned artifact upload"
  end

  def test_backend_environment_secret_and_retry_are_rejected
    workflow = parsed_valid_workflow
    runner = workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps")
                     .find { |step| step["run"].to_s.start_with?("Scripts/run-app-ui-smoke.sh") }
    runner["run"] = "#{runner.fetch("run")} --retry-tests-on-failure"
    runner["env"] = { "MAVIO_REAL_BACKEND_BASE_URL" => "${{ secrets.BACKEND_URL }}" }
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must not declare environment variables"
    assert_includes stderr, "must not depend on backend environment or secrets"
    assert_includes stderr, "must not enable retries"
  end

  def test_extra_job_or_trigger_fails
    workflow = parsed_valid_workflow
    workflow.fetch("jobs")["bypass"] = { "runs-on" => "macos-latest", "steps" => [] }
    (workflow["on"] || workflow[true])["push"] = {}
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must contain exactly the app-ui-smoke job"
    assert_includes stderr, "must trigger only on pull_request"
  end

  private

  def validate
    Open3.capture3(
      "/usr/bin/ruby",
      "--disable=gems",
      VALIDATOR,
      "--root",
      @root
    )
  end

  def workflow_path
    File.join(@root, ".github/workflows/app-ui-smoke.yml")
  end

  def write_workflow(contents)
    File.write(workflow_path, contents)
  end

  def parsed_valid_workflow
    YAML.safe_load(
      valid_workflow,
      permitted_classes: [],
      permitted_symbols: [],
      aliases: true
    )
  end

  def write_workflow_data(workflow)
    write_workflow(YAML.dump(workflow))
  end

  def upload_step(workflow)
    workflow.fetch("jobs").fetch("app-ui-smoke").fetch("steps")
            .find { |step| step["uses"].to_s.start_with?("actions/upload-artifact@") }
  end

  def valid_workflow
    <<~'YAML'
      name: App UI Smoke

      on:
        pull_request: {}

      permissions:
        contents: read

      jobs:
        app-ui-smoke:
          name: App UI smoke gate
          runs-on: macos-latest
          timeout-minutes: 15
          steps:
            - name: Checkout iOS repo
              uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5
              with:
                submodules: recursive
                persist-credentials: false
            - name: Validate App automation policy
              shell: /bin/sh -e {0}
              run: ruby Scripts/validate-app-automation-plan.rb
            - name: Run canonical App UI smoke gate
              shell: /bin/sh -e {0}
              run: Scripts/run-app-ui-smoke.sh --output-dir artifacts/app-ui-smoke
            - name: Upload App UI smoke evidence
              if: always()
              uses: actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02
              with:
                name: app-ui-smoke-evidence
                path: artifacts/app-ui-smoke
                if-no-files-found: error
    YAML
  end
end
