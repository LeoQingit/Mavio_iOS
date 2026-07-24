#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "yaml"

class ValidateAppUnitWorkflowTests < Minitest::Test
  VALIDATOR = File.expand_path("validate-app-unit-workflow.rb", __dir__)

  def setup
    @root = Dir.mktmpdir("mavio-app-workflow")
    FileUtils.mkdir_p(File.join(@root, ".github/workflows"))
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_two_job_thin_workflow_is_accepted
    write_workflow(valid_workflow)

    stdout, stderr, status = validate

    assert status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout, "App unit workflow policy passed"
  end

  def test_required_check_context_names_cannot_drift
    workflow = parsed_valid_workflow
    workflow.fetch("jobs").fetch("app-unit")["name"] = "Renamed unit job"
    workflow.fetch("jobs").fetch("app-coverage")["name"] = "Renamed coverage job"
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "app-unit name must remain App deterministic unit gate"
    assert_includes stderr, "app-coverage name must remain App coverage baseline"
  end

  def test_malformed_yaml_fails_closed
    write_workflow("on: [\n")

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "workflow YAML parse failure"
  end

  def test_missing_artifact_upload_fails_closed
    workflow = parsed_valid_workflow
    steps = workflow.fetch("jobs").fetch("app-unit").fetch("steps")
    steps.reject! { |step| step["uses"].to_s.start_with?("actions/upload-artifact@") }
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "app-unit must have exactly one fail-closed artifact upload"
  end

  def test_artifact_ignore_policy_fails_closed
    workflow = parsed_valid_workflow
    upload = workflow.fetch("jobs").fetch("app-unit").fetch("steps")
                     .find { |step| step["uses"].to_s.start_with?("actions/upload-artifact@") }
    upload.fetch("with")["if-no-files-found"] = "ignore"
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "fail when files are missing"
  end

  def test_quoted_continue_on_error_cannot_mask_zero_or_failed_execution
    workflow = parsed_valid_workflow
    runner = workflow.fetch("jobs").fetch("app-unit").fetch("steps")
                     .find { |step| step["run"] == "Scripts/run-app-unit-tests.sh" }
    runner["continue-on-error"] = "true"
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must not use continue-on-error"
  end

  def test_trigger_path_filter_is_rejected
    workflow = parsed_valid_workflow
    (workflow["on"] || workflow[true])["pull_request"] = { "paths" => ["Mavio/**"] }
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must not use paths or paths-ignore filters"
  end

  def test_live_backend_secret_dependency_is_rejected
    workflow = parsed_valid_workflow
    runner = workflow.fetch("jobs").fetch("app-unit").fetch("steps")
                     .find { |step| step["run"] == "Scripts/run-app-unit-tests.sh" }
    runner.fetch("env")["MAVIO_APP_TEST_LOG_DIR"] = "${{ secrets.MAVIO_TEST_BASE_URL }}"
    write_workflow_data(workflow)

    _stdout, stderr, status = validate

    refute status.success?
    assert_includes stderr, "must not depend on secrets or live-backend environment"
  end

  private

  def validate
    Open3.capture3("/usr/bin/ruby", "--disable=gems", VALIDATOR, "--root", @root)
  end

  def write_workflow(contents)
    File.write(File.join(@root, ".github/workflows/app-unit.yml"), contents)
  end

  def parsed_valid_workflow
    YAML.safe_load(valid_workflow, permitted_classes: [], permitted_symbols: [], aliases: true)
  end

  def write_workflow_data(workflow)
    write_workflow(YAML.dump(workflow))
  end

  def valid_workflow
    <<~'YAML'
      name: App Unit Tests

      on:
        pull_request: {}
        push:
          branches:
            - main
        workflow_dispatch:

      permissions:
        contents: read

      jobs:
        app-unit:
          name: App deterministic unit gate
          runs-on: macos-latest
          timeout-minutes: 60
          steps:
            - name: Checkout iOS repo
              uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5
              with:
                submodules: recursive
                persist-credentials: false
            - name: Validate App unit workflow policy
              shell: /bin/sh -e {0}
              run: /usr/bin/ruby --disable=gems Scripts/validate-app-unit-workflow.rb
            - name: Run canonical App unit gate
              shell: /bin/sh -e {0}
              env:
                MAVIO_APP_TEST_LOG_DIR: ${{ github.workspace }}/.app-test-logs/unit-ci
              run: Scripts/run-app-unit-tests.sh
            - name: Upload App unit evidence
              if: always()
              uses: actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02
              with:
                name: app-unit-evidence
                path: .app-test-logs/unit-ci/**
                if-no-files-found: error

        app-coverage:
          name: App coverage baseline
          runs-on: macos-latest
          timeout-minutes: 60
          steps:
            - name: Checkout iOS repo
              uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5
              with:
                submodules: recursive
                persist-credentials: false
            - name: Collect canonical App coverage baseline
              shell: /bin/sh -e {0}
              env:
                MAVIO_APP_COVERAGE_LOG_DIR: ${{ github.workspace }}/.app-test-logs/coverage-ci
              run: Scripts/run-app-coverage.sh
            - name: Upload App coverage evidence
              if: always()
              uses: actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02
              with:
                name: app-coverage-evidence
                path: .app-test-logs/coverage-ci/**
                if-no-files-found: error
    YAML
  end
end
