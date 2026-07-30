#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "timeout"

class RunAppCoverageTests < Minitest::Test
  SOURCE_RUNNER = File.expand_path("run-app-coverage.sh", __dir__)
  SOURCE_SUMMARIZER = File.expand_path("summarize-app-coverage.rb", __dir__)
  SOURCE_PROVENANCE = File.expand_path("capture-worktree-provenance.rb", __dir__)

  def setup
    @root = Dir.mktmpdir("mavio-app-coverage-runner")
    @scripts = File.join(@root, "Scripts")
    @fake_bin = File.join(@root, "bin")
    @logs = File.join(@root, "logs")
    @tool_invocations = File.join(@root, "tool-invocations.log")
    FileUtils.mkdir_p([@scripts, @fake_bin, File.join(@root, "Mavio")])
    File.write(File.join(@root, "Mavio", "App.swift"), "let value = 1\n")
    write_runtime_truth_documents
    FileUtils.cp(SOURCE_RUNNER, File.join(@scripts, "run-app-coverage.sh"))
    FileUtils.cp(SOURCE_SUMMARIZER, File.join(@scripts, "summarize-app-coverage.rb"))
    FileUtils.cp(SOURCE_PROVENANCE, File.join(@scripts, "capture-worktree-provenance.rb")) if File.file?(SOURCE_PROVENANCE)
    write_fake_unit_runner
    write_fake_tools
    initialize_repository
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_failed_canonical_gate_exports_coverage_evidence_but_stays_failed
    stdout, stderr, status = Open3.capture3(environment("FAKE_UNIT_STATUS" => "7"), runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    assert File.file?(File.join(@logs, "artifacts", "app-coverage.json"))
    assert File.file?(File.join(@logs, "artifacts", "app-coverage-summary.json")), "#{stdout}\n#{stderr}"
    metadata = File.read(File.join(@logs, "artifacts", "metadata.json"))
    assert_includes metadata, '"unitGateStatus": 7'
    assert_includes metadata, '"coverageExported": true'
    assert_includes metadata, '"headCommit":'
    assert_includes metadata, '"worktreeDirty": false'
    assert_match(/"worktreeDigest": "[0-9a-f]{64}"/, metadata)
    assert File.file?(File.join(@logs, "artifacts", "worktree-provenance.json"))
    invocations = File.read(@tool_invocations)
    assert_includes invocations, "xcrun xccov view --report --json"
  end

  def test_postflight_failure_with_current_marker_keeps_diagnostic_coverage
    stdout, stderr, status = Open3.capture3(
      environment("FAKE_POSTFLIGHT_FAILURE" => "1"),
      runner
    )

    refute status.success?, "#{stdout}\n#{stderr}"
    metadata = JSON.parse(File.read(File.join(@logs, "artifacts", "metadata.json")))
    assert_equal 8, metadata.fetch("unitGateStatus")
    assert metadata.fetch("coverageExported")
    refute metadata.fetch("evidenceAccepted")
    assert_includes File.read(@tool_invocations), "xcrun xccov view --report --json"
  end

  def test_missing_provenance_tool_fails_before_starting_the_unit_gate
    FileUtils.rm_f(File.join(@scripts, "capture-worktree-provenance.rb"))

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    refute File.exist?(File.join(@logs, "unit", "unit-runner-started"))
  end

  def test_dirty_successful_run_is_bound_to_more_than_head
    File.write(File.join(@root, "Mavio", "Dirty.swift"), "let dirty = true\n")
    head, git_stderr, git_status = Open3.capture3("git", "-C", @root, "rev-parse", "HEAD")
    assert git_status.success?, git_stderr
    head = head.strip

    stdout, stderr, status = Open3.capture3(environment, runner)

    assert status.success?, "#{stdout}\n#{stderr}"
    metadata = JSON.parse(File.read(File.join(@logs, "artifacts", "metadata.json")))
    assert_equal head, metadata.fetch("headCommit")
    assert metadata.fetch("worktreeDirty")
    assert_match(/\A[0-9a-f]{64}\z/, metadata.fetch("worktreeDigest"))
    assert_equal "artifacts/worktree-provenance.json", metadata.fetch("worktreeProvenanceManifest")
    assert metadata.fetch("provenanceStable")
    assert metadata.fetch("evidenceAccepted")
    assert_equal "docs/app-automation-test-inventory.json", metadata.fetch("inventoryEvidencePath")
    assert_equal "a" * 64, metadata.fetch("inventorySourceFingerprint")
    assert_equal 1, metadata.fetch("canonicalDeterministicCount")
    before = JSON.parse(File.read(File.join(@logs, "artifacts", "worktree-provenance.json")))
    after = JSON.parse(File.read(File.join(@logs, "artifacts", "worktree-provenance-after.json")))
    assert_equal before, after
  end

  def test_malformed_inventory_metadata_fails_closed_before_unit_execution
    File.write(File.join(@root, "docs/app-automation-test-inventory.json"), "{")

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    refute File.exist?(File.join(@logs, "unit", "unit-runner-started"))
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_includes invocations, "xccov"
  end

  def test_inventory_fingerprint_and_plan_count_mismatch_fail_closed
    inventory_path = File.join(@root, "docs/app-automation-test-inventory.json")
    inventory = JSON.parse(File.read(inventory_path))
    inventory["sourceFingerprint"] = "not-a-sha256"
    File.write(inventory_path, "#{JSON.generate(inventory)}\n")
    _stdout, _stderr, malformed_status = Open3.capture3(environment, runner)
    refute malformed_status.success?

    FileUtils.remove_entry(@logs) if File.exist?(@logs)
    write_runtime_truth_documents
    File.write(File.join(@root, "docs/app-automation-test-plan.md"), "canonicalDeterministicCount=2\n")
    _stdout, _stderr, mismatch_status = Open3.capture3(environment, runner)
    refute mismatch_status.success?
  end

  def test_provenance_capture_failure_fails_before_starting_the_unit_gate
    FileUtils.mv(File.join(@root, ".git"), File.join(@root, ".git-disabled"))

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    refute File.exist?(File.join(@logs, "unit", "unit-runner-started"))
  end

  def test_stale_inventory_stops_before_xcode_and_swift_version_tools
    stdout, stderr, status = Open3.capture3(
      environment("FAKE_STALE_INVENTORY" => "1"),
      runner
    )

    refute status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout + stderr, "source fingerprint mismatch"
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_includes invocations, "xcodebuild"
    refute_includes invocations, "swift"
    refute_includes invocations, "xcrun"
  end

  def test_nonempty_run_directory_fails_before_unit_tools_and_provenance
    FileUtils.mkdir_p(@logs)
    File.write(File.join(@logs, "leftover.txt"), "old run\n")

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout + stderr, "coverage log directory must be empty"
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_match(/xcodebuild|swift|xcrun/, invocations)
    refute File.exist?(File.join(@logs, "unit", "unit-runner-started"))
    refute File.exist?(File.join(@logs, "artifacts", "worktree-provenance.json"))
  end

  def test_symlink_run_directory_is_rejected_for_empty_nonempty_and_broken_targets
    targets = {
      "empty" => File.join(@root, "empty-log-target"),
      "nonempty" => File.join(@root, "nonempty-log-target"),
      "broken" => File.join(@root, "missing-log-target"),
    }
    FileUtils.mkdir_p(targets.fetch("empty"))
    FileUtils.mkdir_p(targets.fetch("nonempty"))
    File.write(File.join(targets.fetch("nonempty"), "old.txt"), "old\n")

    targets.each do |label, target|
      FileUtils.rm_f(@logs)
      File.symlink(target, @logs)
      FileUtils.rm_f(@tool_invocations)

      stdout, stderr, status = Open3.capture3(environment, runner)

      refute status.success?, "#{label} symlink unexpectedly passed\n#{stdout}\n#{stderr}"
      assert_includes stdout + stderr, "symbolic link", label
      invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
      refute_match(/xcodebuild|swift|xcrun/, invocations, label)
      refute File.exist?(File.join(target, "artifacts", "worktree-provenance.json")), label
    end
  ensure
    FileUtils.rm_f(@logs) if File.symlink?(@logs)
  end

  def test_existing_non_directory_run_path_is_rejected_before_tools
    File.write(@logs, "not a directory\n")

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout + stderr, "is not a directory"
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_match(/xcodebuild|swift|xcrun/, invocations)
  end

  def test_old_result_and_stale_marker_cannot_be_reused_for_stale_inventory
    old_result = File.join(@logs, "unit", "MavioTests", "MavioTests.xcresult")
    stale_marker = File.join(@logs, "unit", "preflight", "inventory-validation.success")
    FileUtils.mkdir_p(old_result)
    FileUtils.mkdir_p(File.dirname(stale_marker))
    File.write(File.join(old_result, "Info.plist"), "old result\n")
    File.write(stale_marker, "old marker\n")

    stdout, stderr, status = Open3.capture3(
      environment("FAKE_STALE_INVENTORY" => "1"),
      runner
    )

    refute status.success?, "#{stdout}\n#{stderr}"
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_match(/xcodebuild|swift|xcrun/, invocations)
    refute File.exist?(File.join(@logs, "artifacts", "worktree-provenance.json"))
  end

  def test_existing_empty_run_directory_is_allowed
    FileUtils.mkdir_p(@logs)

    stdout, stderr, status = Open3.capture3(
      environment("FAKE_REQUIRE_RUN_LOCK" => "1"),
      runner
    )

    assert status.success?, "#{stdout}\n#{stderr}"
    assert File.file?(File.join(@logs, "artifacts", "metadata.json"))
    refute File.exist?(File.join(@logs, ".app-coverage-run.lock"))
  end

  def test_concurrent_run_is_rejected_while_first_process_owns_lock
    ready = File.join(@root, "preflight-ready")
    release = File.join(@root, "preflight-release")
    stdin, stdout, stderr, wait_thread = Open3.popen3(
      environment(
        "FAKE_BLOCK_PREFLIGHT" => "1",
        "FAKE_PREFLIGHT_READY" => ready,
        "FAKE_PREFLIGHT_RELEASE" => release
      ),
      runner
    )
    stdin.close
    Timeout.timeout(10) { sleep 0.02 until File.file?(ready) }
    assert File.directory?(File.join(@logs, ".app-coverage-run.lock"))

    second_stdout, second_stderr, second_status = Open3.capture3(environment, runner)

    refute second_status.success?, "#{second_stdout}\n#{second_stderr}"
    assert_includes second_stdout + second_stderr, "coverage log directory must be empty"
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_match(/xcodebuild|swift|xcrun/, invocations)

    File.write(release, "continue\n")
    first_status = Timeout.timeout(20) { wait_thread.value }
    assert first_status.success?, "#{stdout.read}\n#{stderr.read}"
    refute File.exist?(File.join(@logs, ".app-coverage-run.lock"))
  ensure
    File.write(release, "continue\n") if release && !File.exist?(release)
    Process.kill("KILL", wait_thread.pid) if wait_thread&.alive?
    stdout&.close
    stderr&.close
  end

  def test_residual_run_lock_fails_closed_without_deleting_artifacts
    lock = File.join(@logs, ".app-coverage-run.lock")
    artifact = File.join(@logs, "keep-me.txt")
    FileUtils.mkdir_p(lock)
    File.write(artifact, "keep\n")

    stdout, stderr, status = Open3.capture3(environment, runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    assert_includes stdout + stderr, "coverage log directory must be empty"
    assert File.directory?(lock)
    assert_equal "keep\n", File.read(artifact)
    invocations = File.file?(@tool_invocations) ? File.read(@tool_invocations) : ""
    refute_match(/xcodebuild|swift|xcrun/, invocations)
  end

  def test_tracked_source_drift_during_unit_gate_rejects_evidence
    assert_drift_rejected("tracked")
  end

  def test_untracked_source_drift_during_unit_gate_rejects_evidence
    assert_drift_rejected("untracked")
  end

  def test_head_change_during_unit_gate_rejects_evidence
    assert_drift_rejected("head")
  end

  def test_submodule_drift_during_unit_gate_rejects_evidence
    child = Dir.mktmpdir("mavio-coverage-drift-submodule")
    initialize_git_repository(child)
    FileUtils.mkdir_p(File.join(child, "Sources"))
    File.write(File.join(child, "Sources", "API.swift"), "let api = 1\n")
    commit_all(child, "submodule fixture")
    system(
      "git", "-C", @root, "-c", "protocol.file.allow=always",
      "submodule", "add", "-q", child, "Packages/MavioNetwork",
      exception: true
    )
    commit_all(@root, "add submodule")

    assert_drift_rejected("submodule")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  def test_plan_drift_during_unit_gate_rejects_evidence_but_keeps_diagnostics
    assert_drift_rejected("plan")
  end

  def test_inventory_drift_during_unit_gate_rejects_evidence_but_keeps_diagnostics
    assert_drift_rejected("inventory")
  end

  private

  def runner
    File.join(@scripts, "run-app-coverage.sh")
  end

  def environment(overrides = {})
    {
      "PATH" => "#{@fake_bin}:/usr/bin:/bin:/usr/sbin:/sbin",
      "MAVIO_APP_COVERAGE_LOG_DIR" => @logs,
      "FAKE_REPO_ROOT" => File.realpath(@root),
      "FAKE_TOOL_INVOCATIONS" => @tool_invocations,
    }.merge(overrides)
  end

  def write_executable(path, contents)
    File.write(path, contents)
    FileUtils.chmod(0o755, path)
  end

  def write_fake_unit_runner
    write_executable(File.join(@scripts, "run-app-unit-tests.sh"), <<~'BASH')
      #!/bin/bash
      mkdir -p "$MAVIO_APP_TEST_LOG_DIR"
      preflight_dir="$MAVIO_APP_TEST_LOG_DIR/preflight"
      preflight_marker="$preflight_dir/inventory-validation.success"
      mkdir -p "$preflight_dir"
      rm -f "$preflight_marker"
      if [[ "${1:-}" == "__validate_inventory" && "${FAKE_REQUIRE_RUN_LOCK:-}" == "1" ]]; then
        [[ -d "$MAVIO_APP_TEST_LOG_DIR/../.app-coverage-run.lock" ]] || {
          printf 'missing coverage run lock\n' >&2
          exit 11
        }
      fi
      if [[ "${1:-}" == "__validate_inventory" && "${FAKE_BLOCK_PREFLIGHT:-}" == "1" ]]; then
        : >"$FAKE_PREFLIGHT_READY"
        while [[ ! -e "$FAKE_PREFLIGHT_RELEASE" ]]; do
          sleep 0.02
        done
      fi
      if [[ "${FAKE_STALE_INVENTORY:-}" == "1" ]]; then
        printf '%s\n' 'source fingerprint mismatch' >"$MAVIO_APP_TEST_LOG_DIR/preflight/inventory-validation.log"
        cat "$MAVIO_APP_TEST_LOG_DIR/preflight/inventory-validation.log" >&2
        exit 1
      fi
      marker_tmp="$preflight_dir/.inventory-validation.success.$$"
      printf 'passed\n' >"$marker_tmp"
      mv "$marker_tmp" "$preflight_marker"
      if [[ "${1:-}" == "__validate_inventory" ]]; then
        exit 0
      fi
      printf 'started\n' >"$MAVIO_APP_TEST_LOG_DIR/unit-runner-started"
      case "${FAKE_MUTATION:-}" in
        tracked)
          printf 'let value = 2\n' >"$FAKE_REPO_ROOT/Mavio/App.swift"
          ;;
        untracked)
          printf 'let drift = true\n' >"$FAKE_REPO_ROOT/Mavio/Drift.swift"
          ;;
        submodule)
          printf 'let api = 2\n' >"$FAKE_REPO_ROOT/Packages/MavioNetwork/Sources/API.swift"
          ;;
        head)
          printf 'let value = 3\n' >"$FAKE_REPO_ROOT/Mavio/App.swift"
          git -C "$FAKE_REPO_ROOT" add Mavio/App.swift
          git -C "$FAKE_REPO_ROOT" commit -q -m 'mutate during gate'
          ;;
        plan)
          printf '\nruntime plan drift\n' >>"$FAKE_REPO_ROOT/docs/app-automation-test-plan.md"
          ;;
        inventory)
          printf '\n' >>"$FAKE_REPO_ROOT/docs/app-automation-test-inventory.json"
          ;;
      esac
      result="$MAVIO_APP_TEST_LOG_DIR/MavioTests/MavioTests.xcresult"
      mkdir -p "$result"
      printf 'probe' >"$result/Info.plist"
      if [[ "${FAKE_POSTFLIGHT_FAILURE:-}" == "1" ]]; then
        printf 'source fingerprint mismatch in postflight\n' >&2
        exit 8
      fi
      exit "${FAKE_UNIT_STATUS:-0}"
    BASH
  end

  def write_fake_tools
    write_executable(File.join(@fake_bin, "xcodebuild"), <<~'BASH')
      #!/bin/bash
      printf 'xcodebuild %s\n' "$*" >>"$FAKE_TOOL_INVOCATIONS"
      printf 'Xcode Probe\nBuild version Probe\n'
    BASH
    write_executable(File.join(@fake_bin, "swift"), <<~'BASH')
      #!/bin/bash
      printf 'swift %s\n' "$*" >>"$FAKE_TOOL_INVOCATIONS"
      printf 'Swift Probe\n'
    BASH
    write_executable(File.join(@fake_bin, "xcrun"), <<~'BASH')
      #!/bin/bash
      printf 'xcrun %s\n' "$*" >>"$FAKE_TOOL_INVOCATIONS"
      if [[ "$1 $2 $3 $4" == "xccov view --report --json" ]]; then
        printf '[{"name":"Mavio.app","files":[{"name":"%s/Mavio/App.swift","coveredLines":3,"executableLines":4}]}]\n' "$FAKE_REPO_ROOT"
      elif [[ "$1 $2 $3" == "xccov view --report" ]]; then
        printf 'Mavio.app 75%%\n'
      else
        exit 2
      fi
    BASH
  end

  def initialize_repository
    initialize_git_repository(@root)
    commit_all(@root, "fixture")
  end

  def write_runtime_truth_documents
    docs = File.join(@root, "docs")
    FileUtils.mkdir_p(docs)
    File.write(
      File.join(docs, "app-automation-test-inventory.json"),
      "#{JSON.generate({
        "schemaVersion" => 1,
        "sourceFingerprint" => "a" * 64,
        "canonicalDeterministicCount" => 1,
      })}\n"
    )
    File.write(
      File.join(docs, "app-automation-test-plan.md"),
      "Runtime truth: `canonicalDeterministicCount=1`\n"
    )
  end

  def initialize_git_repository(repository)
    system("git", "-C", repository, "init", "-q", exception: true)
    system("git", "-C", repository, "config", "user.email", "probe@example.invalid", exception: true)
    system("git", "-C", repository, "config", "user.name", "Coverage Probe", exception: true)
  end

  def commit_all(repository, message)
    system("git", "-C", repository, "add", "-A", exception: true)
    system("git", "-C", repository, "commit", "-q", "-m", message, exception: true)
  end

  def assert_drift_rejected(mutation)
    stdout, stderr, status = Open3.capture3(environment("FAKE_MUTATION" => mutation), runner)

    refute status.success?, "#{stdout}\n#{stderr}"
    metadata = JSON.parse(File.read(File.join(@logs, "artifacts", "metadata.json")))
    refute metadata.fetch("provenanceStable")
    refute metadata.fetch("evidenceAccepted")
    assert metadata.fetch("coverageExported")
    assert File.file?(File.join(@logs, "artifacts", "app-coverage.json"))
    assert File.file?(File.join(@logs, "artifacts", "app-coverage-summary.json"))
    assert File.file?(File.join(@logs, "artifacts", "worktree-provenance-after.json"))
  end
end
