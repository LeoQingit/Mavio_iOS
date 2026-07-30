#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "set"

class WorktreeProvenance
  RUNTIME_TRUTH_DOCUMENTS = %w[
    docs/app-automation-test-inventory.json
    docs/app-automation-test-plan.md
  ].freeze
  ROOT_SCOPES = %w[
    .gitignore
    .gitmodules
    Mavio
    Mavio.xcodeproj
    MavioInteractionUITests
    MavioTests
    NetworkContractFixtures
    NetworkContractFixtures.sha256
    Packages
    Scripts
    Tools
  ].concat(RUNTIME_TRUTH_DOCUMENTS).freeze
  EXCLUDED_COMPONENTS = %w[
    .git
    .app-test-logs
    .network-test-logs
    .real-backend-test-logs
    .build
    build
    DerivedData
    DerivedSources
    xcuserdata
  ].freeze
  MAX_SUBMODULE_DEPTH = 8

  def self.manifest(repo_root)
    {
      "schemaVersion" => 1,
      "scope" => ROOT_SCOPES,
      "excludedComponents" => EXCLUDED_COMPONENTS
    }.merge(new(repo_root, root: true).capture)
  end

  def self.repository_identity(path)
    return unless File.directory?(path)

    requested = File.realpath(path)
    top = git_at(requested, "rev-parse", "--show-toplevel")
    git_dir = git_at(requested, "rev-parse", "--absolute-git-dir")
    return unless top && git_dir

    top = File.realpath(top.strip)
    git_dir = File.realpath(git_dir.strip)
    return unless top == requested && File.directory?(git_dir)

    [top, git_dir]
  rescue Errno::ENOENT
    nil
  end

  def self.git_at(path, *arguments)
    stdout, _stderr, status = Open3.capture3(
      "git", "-c", "core.quotepath=false", "-C", path, *arguments
    )
    status.success? ? stdout : nil
  end

  def initialize(repo_root, root: false, visited: Set.new, depth: 0)
    @identity = self.class.repository_identity(repo_root)
    raise "path is not the root of a checked-out Git worktree" unless @identity
    raise "Git worktree recursion cycle detected" if visited.include?(@identity)

    @repo_root = @identity.fetch(0)
    @scopes = root ? ROOT_SCOPES : []
    @visited = visited.dup.add(@identity)
    @depth = depth
  end

  def capture
    validate_runtime_truth_documents! unless @scopes.empty?
    entries = files.map { |path| entry_for(path) }.compact.sort_by { |entry| entry.fetch("path") }
    {
      "headCommit" => git("rev-parse", "HEAD").strip,
      "worktreeDirty" => dirty?(entries),
      "worktreeDigest" => self.class.digest(entries),
      "entries" => entries
    }
  end

  def self.digest(entries)
    Digest::SHA256.hexdigest(JSON.generate(entries))
  end

  private

  def validate_runtime_truth_documents!
    RUNTIME_TRUTH_DOCUMENTS.each do |path|
      absolute_path = File.join(@repo_root, path)
      raise "runtime truth document is missing: #{path}" unless File.exist?(absolute_path) || File.symlink?(absolute_path)
      raise "runtime truth document is a symbolic link: #{path}" if File.symlink?(absolute_path)
      raise "runtime truth document is not an ordinary file: #{path}" unless File.lstat(absolute_path).file?

      raise "runtime truth document must not be ignored: #{path}" if ignored?(path)
    end
  end

  def ignored?(path)
    _stdout, stderr, status = Open3.capture3(
      "git", "-c", "core.quotepath=false", "-C", @repo_root,
      "check-ignore", "--no-index", "-q", "--", path
    )
    return true if status.success?
    return false if status.exitstatus == 1

    raise "git check-ignore failed (status #{status.exitstatus}): #{stderr.strip}"
  end

  def git(*arguments)
    stdout, stderr, status = Open3.capture3(
      "git", "-c", "core.quotepath=false", "-C", @repo_root, *arguments
    )
    return stdout if status.success?

    raise "git #{arguments.first} failed (status #{status.exitstatus}): #{stderr.strip}"
  end

  def path_arguments
    @scopes.empty? ? [] : ["--", *@scopes]
  end

  def files
    git("ls-files", "--cached", "--others", "--exclude-standard", "-z", *path_arguments)
      .split("\0")
      .reject(&:empty?)
      .uniq
      .reject { |path| excluded?(path) }
  end

  def index
    @index ||= git("ls-files", "--stage", "-z", *path_arguments).split("\0").each_with_object({}) do |line, result|
      metadata, path = line.split("\t", 2)
      next unless path

      mode, object, stage = metadata.split(" ", 3)
      result[path] = { "mode" => mode, "object" => object } if stage == "0"
    end
  end

  def entry_for(path)
    absolute_path = File.join(@repo_root, path)
    indexed = index[path]
    return submodule_entry(path, absolute_path, indexed) if indexed&.fetch("mode") == "160000"
    unless File.exist?(absolute_path) || File.symlink?(absolute_path)
      return { "path" => path, "type" => "missing", "indexMode" => indexed.fetch("mode") }
    end

    stat = File.lstat(absolute_path)
    if stat.symlink?
      {
        "path" => path,
        "type" => "symlink",
        "mode" => "120000",
        "sha256" => Digest::SHA256.hexdigest(File.readlink(absolute_path))
      }
    elsif stat.file?
      {
        "path" => path,
        "type" => "file",
        "mode" => (stat.mode & 0o111).zero? ? "100644" : "100755",
        "sha256" => Digest::SHA256.file(absolute_path).hexdigest
      }
    else
      raise "unsupported relevant worktree entry type: #{path}"
    end
  end

  def submodule_entry(path, absolute_path, indexed)
    entry = {
      "path" => path,
      "type" => "submodule",
      "expectedCommit" => indexed.fetch("object")
    }
    unless File.exist?(absolute_path) || File.symlink?(absolute_path)
      entry["state"] = "notCheckedOut"
      return entry
    end
    raise "gitlink path is a symbolic link: #{path}" if File.symlink?(absolute_path)
    raise "gitlink path is not a directory: #{path}" unless File.directory?(absolute_path)

    nested_identity = self.class.repository_identity(absolute_path)
    unless nested_identity
      raise "gitlink directory has content but no independent Git identity: #{path}" unless Dir.empty?(absolute_path)

      entry["state"] = "notCheckedOut"
      return entry
    end
    raise "submodule repository cycle detected: #{path}" if @visited.include?(nested_identity)
    raise "submodule recursion depth exceeds #{MAX_SUBMODULE_DEPTH}: #{path}" if @depth >= MAX_SUBMODULE_DEPTH

    nested = self.class.new(
      absolute_path,
      visited: @visited,
      depth: @depth + 1
    ).capture
    entry.merge!(
      "headCommit" => nested.fetch("headCommit"),
      "worktreeDirty" => nested.fetch("worktreeDirty"),
      "worktreeDigest" => nested.fetch("worktreeDigest"),
      "entries" => nested.fetch("entries")
    )
    entry
  end

  def dirty?(entries)
    records = git(
      "status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=all",
      *path_arguments
    ).split("\0")
    index = 0
    while index < records.length
      record = records.fetch(index)
      status = record.byteslice(0, 2)
      paths = [record.byteslice(3..)]
      if status&.match?(/[RC]/)
        index += 1
        paths << records.fetch(index, "")
      end
      return true if paths.compact.any? { |path| included?(path) && !excluded?(path) }

      index += 1
    end
    entries.any? do |entry|
      next false unless entry["type"] == "submodule"

      if entry["state"] == "notCheckedOut"
        File.symlink?(File.join(@repo_root, entry.fetch("path")))
      else
        entry.fetch("worktreeDirty") || entry.fetch("headCommit") != entry.fetch("expectedCommit")
      end
    end
  end

  def included?(path)
    @scopes.empty? || @scopes.any? { |scope| path == scope || path.start_with?("#{scope}/") }
  end

  def excluded?(path)
    path.split("/").any? { |component| EXCLUDED_COMPONENTS.include?(component) }
  end
end

class WorktreeProvenanceManifest
  HASH = /\A[0-9a-f]{64}\z/.freeze
  OBJECT_ID = /\A[0-9a-f]{40}(?:[0-9a-f]{24})?\z/.freeze
  TOP_KEYS = %w[
    entries excludedComponents headCommit schemaVersion scope worktreeDigest worktreeDirty
  ].freeze
  CAPTURE_KEYS = %w[entries headCommit worktreeDigest worktreeDirty].freeze
  FILE_KEYS = %w[mode path sha256 type].freeze
  MISSING_KEYS = %w[indexMode path type].freeze
  SUBMODULE_KEYS = %w[
    entries expectedCommit headCommit path type worktreeDigest worktreeDirty
  ].freeze
  UNCHECKED_SUBMODULE_KEYS = %w[expectedCommit path state type].freeze

  def self.load(path)
    JSON.parse(File.read(path))
  rescue JSON::ParserError
    raise "manifest JSON is malformed"
  end

  def self.validate!(manifest)
    exact_keys!(manifest, TOP_KEYS, "manifest")
    raise "unsupported manifest schemaVersion" unless manifest["schemaVersion"] == 1
    raise "manifest scope does not match the canonical scope" unless manifest["scope"] == WorktreeProvenance::ROOT_SCOPES
    unless manifest["excludedComponents"] == WorktreeProvenance::EXCLUDED_COMPONENTS
      raise "manifest exclusions do not match the canonical exclusions"
    end

    validate_capture!(manifest)
    validate_runtime_truth_entries!(manifest.fetch("entries"))
    manifest
  end

  def self.validate_runtime_truth_entries!(entries)
    WorktreeProvenance::RUNTIME_TRUTH_DOCUMENTS.each do |path|
      matching = entries.select { |entry| entry["path"] == path }
      unless matching.length == 1 && matching.first["type"] == "file"
        raise "runtime truth document entry must be exactly one ordinary file: #{path}"
      end
    end
  end

  def self.validate_capture!(capture)
    object_id!(capture["headCommit"], "headCommit")
    boolean!(capture["worktreeDirty"], "worktreeDirty")
    validate_entries!(capture["entries"])
    digest = capture["worktreeDigest"]
    hash!(digest, "worktreeDigest")
    raise "worktreeDigest does not match entries" unless digest == WorktreeProvenance.digest(capture["entries"])
  end

  def self.validate_entries!(entries)
    raise "entries must be an array" unless entries.is_a?(Array)

    paths = entries.map do |entry|
      raise "entry must be an object" unless entry.is_a?(Hash)

      validate_entry!(entry)
      entry.fetch("path")
    end
    raise "entries must be strictly path-sorted and unique" unless paths == paths.sort && paths.uniq == paths
  end

  def self.validate_entry!(entry)
    path!(entry["path"])
    case entry["type"]
    when "file"
      exact_keys!(entry, FILE_KEYS, "file entry")
      raise "invalid file mode" unless %w[100644 100755].include?(entry["mode"])
      hash!(entry["sha256"], "file sha256")
    when "symlink"
      exact_keys!(entry, FILE_KEYS, "symlink entry")
      raise "invalid symlink mode" unless entry["mode"] == "120000"
      hash!(entry["sha256"], "symlink sha256")
    when "missing"
      exact_keys!(entry, MISSING_KEYS, "missing entry")
      raise "invalid missing indexMode" unless %w[100644 100755 120000].include?(entry["indexMode"])
    when "submodule"
      validate_submodule!(entry)
    else
      raise "unsupported entry type"
    end
  end

  def self.validate_submodule!(entry)
    object_id!(entry["expectedCommit"], "submodule expectedCommit")
    if entry.key?("state")
      exact_keys!(entry, UNCHECKED_SUBMODULE_KEYS, "unchecked submodule entry")
      raise "invalid unchecked submodule state" unless entry["state"] == "notCheckedOut"
      return
    end

    exact_keys!(entry, SUBMODULE_KEYS, "submodule entry")
    validate_capture!(entry)
  end

  def self.exact_keys!(object, expected, context)
    raise "#{context} must be an object" unless object.is_a?(Hash)
    raise "#{context} has an invalid schema" unless object.keys.sort == expected.sort
  end

  def self.path!(path)
    unless path.is_a?(String) && !path.empty? && !path.start_with?("/") &&
           path.split("/").none? { |component| component.empty? || component == "." || component == ".." }
      raise "invalid entry path"
    end
  end

  def self.hash!(value, field)
    raise "invalid #{field}" unless value.is_a?(String) && value.match?(HASH)
  end

  def self.object_id!(value, field)
    raise "invalid #{field}" unless value.is_a?(String) && value.match?(OBJECT_ID)
  end

  def self.boolean!(value, field)
    raise "invalid #{field}" unless value == true || value == false
  end

  private_class_method :validate_capture!, :validate_entries!, :validate_entry!,
                       :validate_submodule!, :validate_runtime_truth_entries!, :exact_keys!,
                       :path!, :hash!, :object_id!, :boolean!
end

options = {}
OptionParser.new do |parser|
  parser.on("--repo-root PATH") { |value| options[:repo_root] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
  parser.on("--validate PATH") { |value| options[:validate] = value }
  parser.on("--compare PATH") { |value| options[:compare] = value }
  parser.on("--against PATH") { |value| options[:against] = value }
end.parse!

begin
  if options[:validate]
    raise "--repo-root is required with --validate" unless options[:repo_root]

    manifest = WorktreeProvenanceManifest.load(options.fetch(:validate))
    WorktreeProvenanceManifest.validate!(manifest)
    current = WorktreeProvenance.manifest(options.fetch(:repo_root))
    raise "manifest is stale relative to the current worktree" unless manifest == current
  elsif options[:compare] || options[:against]
    raise "--compare and --against are both required" unless options[:compare] && options[:against]

    before = WorktreeProvenanceManifest.load(options.fetch(:compare))
    after = WorktreeProvenanceManifest.load(options.fetch(:against))
    WorktreeProvenanceManifest.validate!(before)
    WorktreeProvenanceManifest.validate!(after)
    raise "worktree provenance changed during the test gate" unless before == after
  else
    raise "--repo-root is required" unless options[:repo_root]
    raise "--output is required" unless options[:output]

    manifest = WorktreeProvenance.manifest(options.fetch(:repo_root))
    WorktreeProvenanceManifest.validate!(manifest)
    FileUtils.mkdir_p(File.dirname(File.expand_path(options.fetch(:output))))
    File.write(options.fetch(:output), "#{JSON.pretty_generate(manifest)}\n")
  end
rescue StandardError => error
  warn "error: unable to establish worktree provenance: #{error.message}"
  exit 1
end
