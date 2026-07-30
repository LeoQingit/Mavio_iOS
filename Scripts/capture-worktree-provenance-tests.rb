#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"

class CaptureWorktreeProvenanceTests < Minitest::Test
  TOOL = File.expand_path("capture-worktree-provenance.rb", __dir__)

  def setup
    @root = Dir.mktmpdir("mavio-worktree-provenance")
    git(@root, "init", "-q")
    git(@root, "config", "user.email", "probe@example.invalid")
    git(@root, "config", "user.name", "Provenance Probe")
    write("Mavio/App.swift", "let value = 1\n")
    write(".gitignore", "*.ignored\n")
    write("docs/app-automation-test-inventory.json", "{\"sourceFingerprint\":\"#{'a' * 64}\"}\n")
    write("docs/app-automation-test-plan.md", "canonicalDeterministicCount=1\n")
    commit_all(@root, "initial")
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_digest_is_repeatable_and_tracks_staged_unstaged_and_untracked_content
    clean = capture("clean.json")
    repeated = capture("repeated.json")
    assert_equal clean.fetch("headCommit"), git(@root, "rev-parse", "HEAD").strip
    refute clean.fetch("worktreeDirty")
    assert_equal clean.fetch("worktreeDigest"), repeated.fetch("worktreeDigest")

    write("Mavio/App.swift", "let value = 2\n")
    git(@root, "add", "Mavio/App.swift")
    staged = capture("staged.json")
    assert staged.fetch("worktreeDirty")
    refute_equal clean.fetch("worktreeDigest"), staged.fetch("worktreeDigest")

    write("Mavio/App.swift", "let value = 3\n")
    unstaged = capture("unstaged.json")
    refute_equal staged.fetch("worktreeDigest"), unstaged.fetch("worktreeDigest")

    write("Mavio/NewFeature.swift", "let newFeature = true\n")
    untracked = capture("untracked.json")
    refute_equal unstaged.fetch("worktreeDigest"), untracked.fetch("worktreeDigest")
    assert_equal untracked.fetch("worktreeDigest"), capture("untracked-repeat.json").fetch("worktreeDigest")
    refute JSON.generate(untracked).include?("let newFeature")
  end

  def test_ignored_and_build_derived_files_do_not_change_digest
    baseline = capture("baseline.json")
    write("Mavio/token.ignored", "do-not-hash-this-secret\n")
    write("Mavio/build/generated.swift", "let generated = true\n")
    write(".app-test-logs/coverage/result.txt", "derived evidence\n")

    excluded = capture("excluded.json")
    assert_equal baseline.fetch("worktreeDigest"), excluded.fetch("worktreeDigest")
    refute excluded.fetch("worktreeDirty")
    refute JSON.generate(excluded).include?("do-not-hash-this-secret")
  end

  def test_runtime_truth_documents_are_exactly_scoped_and_fully_hashed
    write("docs/unrelated-notes.md", "outside runtime truth\n")

    manifest = capture("runtime-truth.json")
    assert_includes manifest.fetch("scope"), "docs/app-automation-test-inventory.json"
    assert_includes manifest.fetch("scope"), "docs/app-automation-test-plan.md"
    refute_includes manifest.fetch("scope"), "docs"
    truth_entries = manifest.fetch("entries").select { |entry| entry.fetch("path").start_with?("docs/") }
    assert_equal(
      %w[docs/app-automation-test-inventory.json docs/app-automation-test-plan.md],
      truth_entries.map { |entry| entry.fetch("path") }
    )
    truth_entries.each do |entry|
      assert_equal "file", entry.fetch("type")
      assert_equal "100644", entry.fetch("mode")
      assert_match(/\A[0-9a-f]{64}\z/, entry.fetch("sha256"))
    end
  end

  def test_changing_either_runtime_truth_document_invalidates_old_manifest_and_compare
    %w[
      docs/app-automation-test-inventory.json
      docs/app-automation-test-plan.md
    ].each_with_index do |relative_path, index|
      before_path = File.join(@root, "truth-before-#{index}.json")
      capture(File.basename(before_path))
      File.open(File.join(@root, relative_path), "a") { |file| file.write("\nchanged\n") }
      after_path = File.join(@root, "truth-after-#{index}.json")
      capture(File.basename(after_path))

      refute validate(before_path).last.success?, relative_path
      refute compare(before_path, after_path).last.success?, relative_path
      git(@root, "checkout", "--", relative_path)
    end
  end

  def test_untracked_runtime_truth_document_is_still_hashed
    path = "docs/app-automation-test-plan.md"
    git(@root, "rm", "--cached", path)

    manifest = capture("untracked-runtime-truth.json")
    entry = manifest.fetch("entries").find { |candidate| candidate["path"] == path }
    assert_equal "file", entry.fetch("type")
    assert_equal Digest::SHA256.file(File.join(@root, path)).hexdigest, entry.fetch("sha256")
  end

  def test_runtime_truth_document_must_not_be_ignored
    path = "docs/app-automation-test-plan.md"
    git(@root, "rm", "--cached", path)
    File.open(File.join(@root, ".gitignore"), "a") { |file| file.write("#{path}\n") }

    capture_failure("ignored-runtime-truth.json")
  end

  def test_runtime_truth_document_must_not_be_missing_or_a_symlink
    path = File.join(@root, "docs/app-automation-test-plan.md")
    FileUtils.rm_f(path)
    capture_failure("missing-runtime-truth.json")

    File.symlink("../app-automation-test-inventory.json", path)
    capture_failure("symlink-runtime-truth.json")
  end

  def test_runtime_truth_document_must_be_an_ordinary_file
    path = File.join(@root, "docs/app-automation-test-plan.md")
    FileUtils.rm_f(path)
    FileUtils.mkdir(path)

    capture_failure("directory-runtime-truth.json")
  end

  def test_validator_rejects_runtime_truth_entry_forged_as_a_symlink
    valid_path = File.join(@root, "truth-valid.json")
    valid = capture(File.basename(valid_path))
    forged_path = File.join(@root, "truth-forged-symlink.json")
    forged = Marshal.load(Marshal.dump(valid))
    entry = forged.fetch("entries").find do |candidate|
      candidate["path"] == "docs/app-automation-test-plan.md"
    end
    entry["type"] = "symlink"
    entry["mode"] = "120000"
    forged["worktreeDigest"] = digest(forged.fetch("entries"))
    File.write(forged_path, JSON.generate(forged))

    refute validate(forged_path).last.success?
  end

  def test_checked_out_submodule_content_is_hashed_recursively
    child = create_repository("mavio-worktree-provenance-submodule", "Sources/API.swift", "let api = 1\n")

    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    baseline = capture("submodule-clean.json")

    File.write(File.join(@root, "Packages/MavioNetwork/Sources/API.swift"), "let api = 2\n")
    tracked = capture("submodule-tracked.json")
    assert tracked.fetch("worktreeDirty")
    refute_equal baseline.fetch("worktreeDigest"), tracked.fetch("worktreeDigest")

    File.write(File.join(@root, "Packages/MavioNetwork/Sources/New.swift"), "let newAPI = true\n")
    untracked = capture("submodule-untracked.json")
    refute_equal tracked.fetch("worktreeDigest"), untracked.fetch("worktreeDigest")
    assert_equal untracked.fetch("worktreeDigest"), capture("submodule-repeat.json").fetch("worktreeDigest")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  def test_deinitialized_gitlink_is_recorded_without_recursing_into_parent
    child = create_repository("mavio-worktree-provenance-deinitialized", "Sources/API.swift", "let api = 1\n")
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    git(@root, "submodule", "deinit", "-f", "Packages/MavioNetwork")

    manifest = capture("deinitialized.json")
    submodule = manifest.fetch("entries").find { |entry| entry["path"] == "Packages/MavioNetwork" }
    assert_equal "notCheckedOut", submodule.fetch("state")
    refute submodule.key?("entries")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  def test_deinitialized_gitlink_with_injected_source_fails_closed
    child = create_repository("mavio-worktree-provenance-deinitialized-injected", "Sources/API.swift", "let api = 1\n")
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    git(@root, "submodule", "deinit", "-f", "Packages/MavioNetwork")
    write("Packages/MavioNetwork/Sources/Injected.swift", "let injected = true\n")

    capture_failure("deinitialized-injected.json")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  def test_checked_out_submodule_with_broken_git_identity_fails_closed
    child = create_repository("mavio-worktree-provenance-broken-git", "Sources/API.swift", "let api = 1\n")
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    git_file = File.join(@root, "Packages/MavioNetwork/.git")
    FileUtils.rm_f(git_file)
    File.write(git_file, "gitdir: /does/not/exist\n")

    capture_failure("broken-git-identity.json")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  def test_gitlink_pointing_back_to_an_ancestor_fails_closed
    FileUtils.mkdir_p(File.join(@root, "Packages"))
    head = git(@root, "rev-parse", "HEAD").strip
    git(@root, "update-index", "--add", "--cacheinfo", "160000,#{head},Packages/Loop")
    File.symlink(@root, File.join(@root, "Packages", "Loop"))

    capture_failure("self-cycle.json")
  end

  def test_submodule_depth_overflow_fails_closed
    repositories = []
    nested = create_repository("mavio-worktree-provenance-depth-leaf", "Sources/Leaf.swift", "let leaf = true\n")
    repositories << nested
    10.times do |index|
      parent = create_repository("mavio-worktree-provenance-depth-#{index}", "Sources/Layer.swift", "let layer = #{index}\n")
      git(parent, "-c", "protocol.file.allow=always", "submodule", "add", "-q", nested, "Dependencies/Next")
      commit_all(parent, "add nested layer")
      repositories << parent
      nested = parent
    end
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", nested, "Packages/MavioNetwork")
    commit_all(@root, "add deep submodule")
    git(
      @root, "-c", "protocol.file.allow=always", "submodule", "update",
      "--init", "--recursive", "-q"
    )

    capture_failure("depth-overflow.json")
  ensure
    repositories&.each do |repository|
      FileUtils.remove_entry(repository) if File.exist?(repository)
    end
  end

  def test_nested_checked_out_submodule_changes_are_hashed
    grandchild = create_repository("mavio-worktree-provenance-grandchild", "Sources/Core.swift", "let core = 1\n")
    child = create_repository("mavio-worktree-provenance-child", "Sources/API.swift", "let api = 1\n")
    git(child, "-c", "protocol.file.allow=always", "submodule", "add", "-q", grandchild, "Dependencies/Core")
    commit_all(child, "add nested submodule")
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    nested = File.join(@root, "Packages/MavioNetwork")
    git(nested, "-c", "protocol.file.allow=always", "submodule", "update", "--init", "-q")
    baseline = capture("nested-clean.json")

    File.write(File.join(nested, "Dependencies/Core/Sources/Core.swift"), "let core = 2\n")
    changed = capture("nested-dirty.json")
    refute_equal baseline.fetch("worktreeDigest"), changed.fetch("worktreeDigest")
    assert changed.fetch("worktreeDirty")
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
    FileUtils.remove_entry(grandchild) if grandchild && File.exist?(grandchild)
  end

  def test_validator_rejects_malformed_forged_recursive_and_stale_manifests
    child = create_repository("mavio-worktree-provenance-validation", "Sources/API.swift", "let api = 1\n")
    git(@root, "-c", "protocol.file.allow=always", "submodule", "add", "-q", child, "Packages/MavioNetwork")
    commit_all(@root, "add submodule")
    valid_path = File.join(@root, "valid.json")
    valid = capture("valid.json")
    assert validate(valid_path).last.success?

    malformed_path = File.join(@root, "malformed.json")
    File.write(malformed_path, "{")
    refute validate(malformed_path).last.success?

    forged_path = File.join(@root, "forged.json")
    forged = Marshal.load(Marshal.dump(valid))
    forged["worktreeDigest"] = "0" * 64
    File.write(forged_path, JSON.generate(forged))
    refute validate(forged_path).last.success?

    schema_path = File.join(@root, "bad-schema.json")
    bad_schema = Marshal.load(Marshal.dump(valid))
    bad_schema["schemaVersion"] = 2
    File.write(schema_path, JSON.generate(bad_schema))
    refute validate(schema_path).last.success?

    scope_path = File.join(@root, "bad-scope.json")
    bad_scope = Marshal.load(Marshal.dump(valid))
    bad_scope["scope"] = bad_scope.fetch("scope").reverse
    File.write(scope_path, JSON.generate(bad_scope))
    refute validate(scope_path).last.success?

    exclusions_path = File.join(@root, "bad-exclusions.json")
    bad_exclusions = Marshal.load(Marshal.dump(valid))
    bad_exclusions["excludedComponents"] = bad_exclusions.fetch("excludedComponents").reverse
    File.write(exclusions_path, JSON.generate(bad_exclusions))
    refute validate(exclusions_path).last.success?

    recursive_path = File.join(@root, "recursive-forgery.json")
    recursive = Marshal.load(Marshal.dump(valid))
    submodule = recursive.fetch("entries").find { |entry| entry["type"] == "submodule" }
    submodule.fetch("entries").first["mode"] = "100777"
    submodule["worktreeDigest"] = digest(submodule.fetch("entries"))
    recursive["worktreeDigest"] = digest(recursive.fetch("entries"))
    File.write(recursive_path, JSON.generate(recursive))
    refute validate(recursive_path).last.success?

    unsorted_path = File.join(@root, "unsorted.json")
    unsorted = Marshal.load(Marshal.dump(valid))
    unsorted["entries"] = unsorted.fetch("entries").reverse
    unsorted["worktreeDigest"] = digest(unsorted.fetch("entries"))
    File.write(unsorted_path, JSON.generate(unsorted))
    refute validate(unsorted_path).last.success?

    duplicate_path = File.join(@root, "duplicate.json")
    duplicate = Marshal.load(Marshal.dump(valid))
    duplicate["entries"] << Marshal.load(Marshal.dump(duplicate.fetch("entries").last))
    duplicate["worktreeDigest"] = digest(duplicate.fetch("entries"))
    File.write(duplicate_path, JSON.generate(duplicate))
    refute validate(duplicate_path).last.success?

    bad_path_file = File.join(@root, "bad-path.json")
    bad_path = Marshal.load(Marshal.dump(valid))
    bad_path.fetch("entries").first["path"] = "../escape"
    bad_path["worktreeDigest"] = digest(bad_path.fetch("entries"))
    File.write(bad_path_file, JSON.generate(bad_path))
    refute validate(bad_path_file).last.success?

    bad_hash_file = File.join(@root, "bad-hash.json")
    bad_hash = Marshal.load(Marshal.dump(valid))
    file_entry = bad_hash.fetch("entries").find { |entry| entry["type"] == "file" }
    file_entry["sha256"] = "not-a-hash"
    bad_hash["worktreeDigest"] = digest(bad_hash.fetch("entries"))
    File.write(bad_hash_file, JSON.generate(bad_hash))
    refute validate(bad_hash_file).last.success?

    write("Mavio/App.swift", "let value = 99\n")
    refute validate(valid_path).last.success?
  ensure
    FileUtils.remove_entry(child) if child && File.exist?(child)
  end

  private

  def capture(name)
    output = File.join(@root, name)
    stdout, stderr, status = Open3.capture3(
      "/usr/bin/ruby", "--disable=gems", TOOL,
      "--repo-root", @root,
      "--output", output
    )
    assert status.success?, "#{stdout}\n#{stderr}"
    assert_empty stdout
    JSON.parse(File.read(output))
  end

  def validate(path)
    Open3.capture3(
      "/usr/bin/ruby", "--disable=gems", TOOL,
      "--repo-root", @root,
      "--validate", path
    )
  end

  def compare(before, after)
    Open3.capture3(
      "/usr/bin/ruby", "--disable=gems", TOOL,
      "--compare", before,
      "--against", after
    )
  end

  def capture_failure(name)
    output = File.join(@root, name)
    stdout, _stderr, status = Open3.capture3(
      "/usr/bin/ruby", "--disable=gems", TOOL,
      "--repo-root", @root,
      "--output", output
    )
    refute status.success?
    assert_empty stdout
    refute File.exist?(output)
  end

  def digest(entries)
    Digest::SHA256.hexdigest(JSON.generate(entries))
  end

  def write(relative_path, contents)
    path = File.join(@root, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, contents)
  end

  def commit_all(repo, message)
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", message)
  end

  def create_repository(prefix, relative_path, contents)
    repository = Dir.mktmpdir(prefix)
    git(repository, "init", "-q")
    git(repository, "config", "user.email", "probe@example.invalid")
    git(repository, "config", "user.name", "Provenance Probe")
    path = File.join(repository, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, contents)
    commit_all(repository, "initial")
    repository
  end

  def git(repo, *arguments)
    stdout, stderr, status = Open3.capture3("git", "-C", repo, *arguments)
    raise "git #{arguments.join(' ')} failed: #{stderr}" unless status.success?

    stdout
  end
end
