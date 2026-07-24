#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
local_codeowners_only=0

ios_required_contexts=(
  "App deterministic unit gate"
  "App coverage baseline"
  "Network CI config gate"
  "iOS unit gate"
  "iOS coverage artifacts"
  "Android JVM unit gate"
)

ios_forbidden_contexts=(
  "Cross-platform real backend"
)

android_required_contexts=(
  "android-network-ci-configuration"
  "android-network-unit"
)

android_network_required_contexts=(
  "android-network-ci-configuration"
  "android-network-unit"
)

empty_forbidden_contexts=()
github_actions_app_id="15368"
trusted_codeowner="@LeoQingit"

ios_required_codeowner_paths=(
  ".github/CODEOWNERS"
  ".github/workflows/**"
  ".github/network-ci/**"
  "Mavio.xcodeproj/**"
  "Mavio/App/AppSessionViewState.swift"
  "Mavio/App/ContentView.swift"
  "Mavio/Domain/UserCore.swift"
  "Mavio/Networking/**"
  "Mavio/Requests/**"
  "NetworkContractFixtures/**"
  "NetworkContractFixtures.sha256"
  "Packages/MavioNetwork"
  ".gitmodules"
  "Scripts/validate-network-ci-config.rb"
  "Scripts/run-network-unit-tests.sh"
  "Scripts/run-network-coverage.sh"
  "Scripts/run-cross-platform-network-tests.sh"
  "Scripts/run-real-backend-tests.sh"
  "Scripts/verify-branch-protection.sh"
  "Scripts/verify-branch-protection-tests.sh"
  "Scripts/run-app-unit-tests.sh"
  "Scripts/run-app-unit-tests-tests.rb"
  "Scripts/run-app-coverage.sh"
  "Scripts/run-app-coverage-tests.rb"
  "Scripts/verify-app-unit-test-evidence.rb"
  "Scripts/verify-app-unit-test-evidence-tests.rb"
  "Scripts/summarize-app-coverage.rb"
  "Scripts/summarize-app-coverage-tests.rb"
  "Scripts/test-fixtures/app-coverage/**"
  "Scripts/capture-worktree-provenance.rb"
  "Scripts/capture-worktree-provenance-tests.rb"
  "Scripts/validate-app-unit-workflow.rb"
  "Scripts/validate-app-unit-workflow-tests.rb"
  "Scripts/validate-app-automation-plan.rb"
  "Scripts/validate-app-automation-plan-tests.rb"
  "docs/app-automation-test-inventory.json"
  "docs/app-automation-test-plan.md"
  "Tools/MavioBackendSmoke"
)

android_required_codeowner_paths=(
  ".github/CODEOWNERS"
  ".github/workflows/**"
  ".github/network-ci/**"
  ".gitmodules"
  "Scripts/validate-*.sh"
  "Scripts/verify-branch-protection.sh"
  "Scripts/verify-branch-protection-tests.sh"
  "build.gradle.kts"
  "settings.gradle.kts"
  "gradle.properties"
  "gradlew"
  "gradlew.bat"
  "gradle/wrapper/**"
  "gradle/verification-metadata.xml"
  "mavio-app-networking/build.gradle.kts"
  "mavio-app-networking/src/**"
  "mavio-network"
  "mavio-network/build.gradle.kts"
  "mavio-network/gradlew"
  "mavio-network/gradlew.bat"
  "mavio-network/gradle/wrapper/**"
  "mavio-network/gradle/verification-metadata.xml"
  "mavio-android-test-host/**"
  "mavio-real-backend-test-support/build.gradle.kts"
  "mavio-real-backend-test-support/src/**"
  "**/gradle.lockfile"
)

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

while (($#)); do
  case "$1" in
    --root)
      [[ "$#" -ge 2 ]] || fail "--root requires a path"
      repo_root="$(cd "$2" 2>/dev/null && pwd)" ||
        fail "--root is not a readable directory: $2"
      shift 2
      ;;
    --local-codeowners-only)
      local_codeowners_only=1
      shift
      ;;
    *)
      fail "unknown option: $1"
      ;;
  esac
done

append_reachable_app_scripts() {
  local discovered
  discovered="$(
    /usr/bin/ruby --disable=gems -e '
      root = File.expand_path(ARGV.fetch(0))
      seeds = %w[
        .github/workflows/app-unit.yml
        Scripts/run-app-unit-tests.sh
        Scripts/run-app-coverage.sh
      ]
      missing = seeds.reject { |path| File.file?(File.join(root, path)) }
      abort "missing canonical App automation dependency root: #{missing.first}" unless missing.empty?

      pending = seeds.dup
      inspected = {}
      until pending.empty?
        relative_path = pending.shift
        next if inspected[relative_path]

        inspected[relative_path] = true
        contents = File.binread(File.join(root, relative_path)).force_encoding("UTF-8").scrub
        references = contents.scan(%r{(?:^|[^A-Za-z0-9_.-])(Scripts/[A-Za-z0-9_./-]+)})
                             .flatten
        sibling_references = contents.scan(%r{\$(?:SCRIPT_DIR|\{SCRIPT_DIR\})/([A-Za-z0-9_./-]+)})
                                     .flatten
                                     .map { |path| File.join(File.dirname(relative_path), path) }

        (references + sibling_references).each do |candidate|
          absolute = File.expand_path(candidate, root)
          next unless absolute.start_with?("#{root}/")

          normalized = absolute.delete_prefix("#{root}/")
          next unless normalized.start_with?("Scripts/")
          next unless File.file?(absolute)
          next if inspected[normalized] || pending.include?(normalized)

          pending << normalized
        end
      end

      puts inspected.keys.grep(/\AScripts\//).sort
    ' -- "$repo_root"
  )" || fail "failed to discover canonical App automation script dependencies"

  local path existing found
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    found=0
    for existing in "${ios_required_codeowner_paths[@]}"; do
      if [[ "$existing" == "$path" ]]; then
        found=1
        break
      fi
    done
    ((found)) || ios_required_codeowner_paths+=("$path")
  done <<<"$discovered"
}

classic_required_checks() {
  local repo="$1"
  local output
  if output="$(
    gh api "repos/${repo}/branches/main/protection/required_status_checks" \
      --jq '
        .strict as $strict |
        (.contexts[]? | [. , "legacy-context", ($strict | tostring)] | @tsv),
        (.checks[]? | [.context, ((.app_id // "any-source") | tostring), ($strict | tostring)] | @tsv)' 2>/dev/null
  )"; then
    printf '%s\n' "$output"
  fi
}

classic_requires_up_to_date_branch() {
  local repo="$1"
  local output
  if output="$(
    gh api "repos/${repo}/branches/main/protection/required_status_checks" \
      --jq 'select(.strict == true) | "true"' 2>/dev/null
  )"; then
    printf '%s\n' "$output"
  fi
}

repository_ruleset_ids() {
  local repo="$1"
  gh api "repos/${repo}/rulesets" --paginate \
    --jq '.[] |
      select(.id != null) |
      .id' 2>/dev/null
}

parse_ruleset_detail() {
  local detail="$1"
  local mode="$2"
  RULESET_DETAIL="$detail" /usr/bin/ruby --disable=gems -rjson -e '
    detail = JSON.parse(ENV.fetch("RULESET_DETAIL"))
    mode = ARGV.fetch(0)
    target = "refs/heads/main"
    exit unless detail["target"] == "branch" && detail["enforcement"] == "active"

    matches_main = lambda do |pattern|
      next true if pattern == "~ALL" || pattern == "~DEFAULT_BRANCH"
      next false unless pattern.is_a?(String)

      File.fnmatch?(pattern, target, File::FNM_PATHNAME)
    end

    ref_names = detail.dig("conditions", "ref_name") || {}
    includes = ref_names.fetch("include", ["~ALL"])
    excludes = ref_names.fetch("exclude", [])
    exit unless includes.any?(&matches_main) && excludes.none?(&matches_main)

    rules = detail.fetch("rules", [])
    case mode
    when "checks"
      rules.select { |rule| rule["type"] == "required_status_checks" }.each do |rule|
        parameters = rule.fetch("parameters", {})
        strict = parameters["strict_required_status_checks_policy"] == true
        parameters.fetch("required_status_checks", []).each do |check|
          integration = check["integration_id"]
          integration = "any-source" if integration.nil?
          puts [check["context"], integration, strict].join("\t")
        end
      end
    when "up-to-date"
      if rules.any? { |rule|
           rule["type"] == "required_status_checks" &&
             rule.dig("parameters", "strict_required_status_checks_policy") == true
         }
        puts "true"
      end
    when "codeowners"
      if rules.any? { |rule|
           rule["type"] == "pull_request" &&
             (rule.dig("parameters", "require_code_owner_review") == true ||
               rule.dig("parameters", "require_code_owner_reviews") == true)
         }
        puts "true"
      end
    else
      abort "unknown ruleset parse mode: #{mode}"
    end
  ' -- "$mode"
}

ruleset_output() {
  local repo="$1"
  local mode="$2"
  local ids id detail output
  if ! ids="$(repository_ruleset_ids "$repo")"; then
    fail "failed to read ${repo}/rulesets; authenticate gh with ruleset read access"
  fi
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    if ! detail="$(gh api "repos/${repo}/rulesets/${id}" --jq '.' 2>/dev/null)"; then
      fail "failed to read ${repo}/rulesets/${id}; authenticate gh with ruleset read access"
    fi
    if ! output="$(parse_ruleset_detail "$detail" "$mode")"; then
      fail "failed to parse ${repo}/rulesets/${id} detail"
    fi
    printf '%s\n' "$output"
  done <<<"$ids"
}

ruleset_required_checks() {
  local repo="$1"
  ruleset_output "$repo" checks
}

ruleset_requires_up_to_date_branch() {
  local repo="$1"
  ruleset_output "$repo" up-to-date
}

classic_requires_code_owner_reviews() {
  local repo="$1"
  local output
  if output="$(
    gh api "repos/${repo}/branches/main/protection/required_pull_request_reviews" \
      --jq 'select(.require_code_owner_reviews == true) | "true"' 2>/dev/null
  )"; then
    printf '%s\n' "$output"
  fi
}

ruleset_requires_code_owner_reviews() {
  local repo="$1"
  ruleset_output "$repo" codeowners
}

check_contexts() {
  cut -f1
}

verify_codeowners_body() {
  local source="$1"
  local required_array_name="$2"
  local body_file="$3"
  local requirement="$4"
  local inventory_file="${5:-}"
  local required_paths=()
  set +u
  eval "required_paths=(\"\${${required_array_name}[@]}\")"
  set -u

  CODEOWNERS_FILE="$body_file" CODEOWNERS_INVENTORY_FILE="$inventory_file" ruby -e '
    source = ARGV.shift
    trusted_owner = ARGV.shift
    requirement = ARGV.shift
    required = ARGV
    body = File.binread(ENV.fetch("CODEOWNERS_FILE"))
    abort "#{source} CODEOWNERS must be smaller than 3 MiB" unless body.bytesize < 3 * 1024 * 1024
    abort "#{source} CODEOWNERS must not contain NUL" if body.include?("\0")
    abort "#{source} CODEOWNERS must be valid UTF-8" unless body.dup.force_encoding(Encoding::UTF_8).valid_encoding?
    body.force_encoding(Encoding::UTF_8)
    inventory_file = ENV.fetch("CODEOWNERS_INVENTORY_FILE", "")
    inventory_paths = if inventory_file.empty?
                        []
                      else
                        File.binread(inventory_file).split("\0").reject(&:empty?).uniq
                      end

    def codeowners_pattern_matches?(pattern, path)
      anchored = pattern.start_with?("/")
      directory_pattern = pattern.end_with?("/")
      normalized_pattern = pattern.delete_prefix("/").delete_suffix("/")
      normalized_path = path.delete_prefix("/")
      return false if normalized_pattern.empty?

      components = normalized_path.split("/")
      ancestors = components.each_index.map { |index| components[0..index].join("/") }
      flags = File::FNM_PATHNAME | File::FNM_DOTMATCH
      if normalized_pattern.end_with?("/**")
        prefix = normalized_pattern.delete_suffix("/**")
        return true if prefix.empty?

        return ancestors[0...-1].any? { |candidate| File.fnmatch?(prefix, candidate, flags) }
      end

      unless anchored || normalized_pattern.include?("/")
        candidates = directory_pattern ? components[0...-1] : components
        return candidates.any? { |component| File.fnmatch?(normalized_pattern, component, flags) }
      end

      return ancestors[0...-1].any? { |candidate| File.fnmatch?(normalized_pattern, candidate, flags) } if directory_pattern
      return true if File.fnmatch?(normalized_pattern, normalized_path, flags)

      final_component = normalized_pattern.split("/").last
      return false if final_component.match?(/[*?]/)

      ancestors[0...-1].any? { |candidate| File.fnmatch?(normalized_pattern, candidate, flags) }
    end

    rules = body.lines.map do |line|
      raw = line.strip
      next if raw.empty? || raw.start_with?("#") || raw.start_with?("\\#")

      stripped = raw.sub(/#.*/, "").strip
      next if stripped.empty?

      tokens = stripped.split(/\s+/)
      pattern = tokens.shift
      next if pattern.start_with?("!") ||
              pattern.include?("[") ||
              pattern.include?("]") ||
              pattern.include?("***")
      [pattern, tokens == [trusted_owner]]
    end.compact

    required_probes = required.flat_map do |required_pattern|
      if required_pattern.end_with?("/**")
        prefix = required_pattern.delete_suffix("/**")
        synthetic = [
          [required_pattern, "#{prefix}/__codeowners_probe__"],
          [required_pattern, "#{prefix}/__codeowners_probe__/nested/__codeowners_probe__"]
        ]
        existing = inventory_paths
          .select { |path| path.start_with?("#{prefix}/") }
          .map { |path| [required_pattern, path] }
        synthetic + existing
      elsif required_pattern.match?(/[*?]/)
        existing = inventory_paths
          .select { |path| codeowners_pattern_matches?(required_pattern, path) }
          .map { |path| [required_pattern, path] }
        [[required_pattern, required_pattern]] + existing
      else
        existing = inventory_paths
          .select { |path| path.start_with?("#{required_pattern}/") }
          .map { |path| [required_pattern, path] }
        [[required_pattern, required_pattern]] + existing
      end
    end.uniq

    missing = required_probes.reject do |_required_pattern, path|
      effective_rule = rules.reverse.find { |pattern, _trusted| codeowners_pattern_matches?(pattern, path) }
      effective_rule&.last
    end

    unless missing.empty?
      abort "#{source} #{requirement} #{missing.first.first}"
    end
  ' -- "$source" "$trusted_codeowner" "$requirement" "${required_paths[@]}"
}

codeowner_inventory_file=""
remote_codeowner_inventory_file=""
remote_codeowners_file=""
codeowner_inventory_files=()

cleanup_codeowner_inventory() {
  local path
  for path in "${codeowner_inventory_files[@]}"; do
    [[ -f "$path" ]] && rm -f -- "$path"
  done
}
trap cleanup_codeowner_inventory EXIT

prepare_ios_codeowner_inventory() {
  local inventory_roots=()
  local requirement
  for requirement in "${ios_required_codeowner_paths[@]}"; do
    if [[ "$requirement" == *"/**" ]]; then
      inventory_roots+=("${requirement%"/**"}")
    elif [[ -d "$repo_root/$requirement" ]]; then
      inventory_roots+=("$requirement")
    fi
  done

  codeowner_inventory_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-codeowners-inventory.XXXXXX"
  )" || fail "failed to create CODEOWNERS inventory file"
  codeowner_inventory_files+=("$codeowner_inventory_file")
  git -C "$repo_root" ls-files \
    --cached \
    --others \
    --exclude-standard \
    -z \
    -- "${inventory_roots[@]}" >"$codeowner_inventory_file" ||
    fail "failed to enumerate existing recursive CODEOWNERS trust-root files"
}

prepare_remote_codeowner_inventory() {
  local repo="$1"
  local ref_file codeowners_errors_file commit_file tree_file blob_file
  local commit_sha tree_sha selection codeowners_path codeowners_blob_sha

  remote_codeowner_inventory_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-codeowners-inventory.XXXXXX"
  )" || fail "failed to create remote CODEOWNERS inventory file"
  codeowner_inventory_files+=("$remote_codeowner_inventory_file")
  remote_codeowners_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-codeowners.XXXXXX"
  )" || fail "failed to create remote CODEOWNERS file"
  codeowner_inventory_files+=("$remote_codeowners_file")

  ref_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-ref.XXXXXX"
  )" || fail "failed to create remote ref response file"
  codeowner_inventory_files+=("$ref_file")
  if ! gh api "repos/${repo}/git/ref/heads/main" --jq '.' >"$ref_file" 2>/dev/null; then
    fail "failed to read ${repo}/main immutable ref"
  fi
  if ! commit_sha="$(
    /usr/bin/ruby --disable=gems -rjson -e '
      document = JSON.parse(File.binread(ARGV.fetch(0)))
      sha = document.dig("object", "sha")
      abort unless document.is_a?(Hash) &&
                   document["ref"] == "refs/heads/main" &&
                   document.dig("object", "type") == "commit" &&
                   sha.is_a?(String) &&
                   sha.match?(/\A[0-9a-f]{40}\z/)
      puts sha
    ' "$ref_file"
  )"; then
    fail "${repo}/main immutable ref is malformed"
  fi

  codeowners_errors_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-codeowners-errors.XXXXXX"
  )" || fail "failed to create CODEOWNERS errors response file"
  codeowner_inventory_files+=("$codeowners_errors_file")
  if ! gh api "repos/${repo}/codeowners/errors?ref=${commit_sha}" --jq '.' \
    >"$codeowners_errors_file" 2>/dev/null; then
    fail "failed to read ${repo}/codeowners/errors at immutable commit ${commit_sha}"
  fi
  if ! /usr/bin/ruby --disable=gems -rjson -e '
    document = JSON.parse(File.binread(ARGV.fetch(0)))
    abort unless document.is_a?(Hash) &&
                 document["errors"].is_a?(Array) &&
                 document["errors"].empty?
  ' "$codeowners_errors_file"; then
    fail "${repo}/codeowners/errors response is malformed or nonempty at immutable commit ${commit_sha}"
  fi

  commit_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-commit.XXXXXX"
  )" || fail "failed to create remote commit response file"
  codeowner_inventory_files+=("$commit_file")
  if ! gh api "repos/${repo}/git/commits/${commit_sha}" --jq '.' >"$commit_file" 2>/dev/null; then
    fail "failed to read ${repo}/git/commits/${commit_sha}"
  fi
  if ! tree_sha="$(
    EXPECTED_COMMIT_SHA="$commit_sha" \
      /usr/bin/ruby --disable=gems -rjson -e '
        document = JSON.parse(File.binread(ARGV.fetch(0)))
        expected = ENV.fetch("EXPECTED_COMMIT_SHA")
        tree_sha = document.dig("tree", "sha")
        abort unless document.is_a?(Hash) &&
                     document["sha"] == expected &&
                     tree_sha.is_a?(String) &&
                     tree_sha.match?(/\A[0-9a-f]{40}\z/)
        puts tree_sha
      ' "$commit_file"
  )"; then
    fail "${repo}/git/commits/${commit_sha} is malformed or mismatched"
  fi

  tree_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-tree.XXXXXX"
  )" || fail "failed to create remote tree response file"
  codeowner_inventory_files+=("$tree_file")
  if ! gh api "repos/${repo}/git/trees/${tree_sha}?recursive=1" --jq '.' >"$tree_file" 2>/dev/null; then
    fail "failed to read ${repo}/git/trees/${tree_sha}"
  fi
  if ! selection="$(
    EXPECTED_TREE_SHA="$tree_sha" \
      REMOTE_INVENTORY_FILE="$remote_codeowner_inventory_file" \
      /usr/bin/ruby --disable=gems -rjson -rset -e '
    document = JSON.parse(File.binread(ARGV.fetch(0)))
    expected_tree_sha = ENV.fetch("EXPECTED_TREE_SHA")
    abort unless document.is_a?(Hash) &&
                 document["sha"] == expected_tree_sha &&
                 document["truncated"] == false &&
                 document["tree"].is_a?(Array)

    seen = Set.new
    entries_by_path = {}
    paths = document.fetch("tree").each_with_object([]) do |entry, result|
      abort unless entry.is_a?(Hash) &&
                   entry["path"].is_a?(String) &&
                   !entry["path"].empty? &&
                   !entry["path"].include?("\0") &&
                   !entry["path"].start_with?("/") &&
                   !entry["path"].end_with?("/") &&
                   entry["type"].is_a?(String) &&
                   %w[blob tree commit].include?(entry["type"]) &&
                   entry["sha"].is_a?(String) &&
                   entry["sha"].match?(/\A[0-9a-f]{40}\z/)
      components = entry["path"].split("/")
      abort if components.any? { |component| component.empty? || component == "." || component == ".." }
      abort unless seen.add?(entry["path"])
      valid_mode = case entry["type"]
                   when "blob" then %w[100644 100755 120000].include?(entry["mode"])
                   when "tree" then entry["mode"] == "040000"
                   when "commit" then entry["mode"] == "160000"
                   end
      abort unless valid_mode
      entries_by_path[entry["path"]] = entry
      next unless entry["type"] == "blob"

      result << entry["path"]
    end
    File.binwrite(ENV.fetch("REMOTE_INVENTORY_FILE"), paths.sort.join("\0") + (paths.empty? ? "" : "\0"))

    selected_path = %w[.github/CODEOWNERS CODEOWNERS docs/CODEOWNERS]
      .find { |path| entries_by_path.key?(path) }
    abort unless selected_path
    selected = entries_by_path.fetch(selected_path)
    abort unless selected["type"] == "blob" && %w[100644 100755].include?(selected["mode"])
    puts "#{selected_path}\t#{selected.fetch("sha")}"
  ' "$tree_file"
  )"; then
    fail "${repo}/main remote main tree is truncated or malformed"
  fi
  IFS=$'\t' read -r codeowners_path codeowners_blob_sha <<<"$selection"

  blob_file="$(
    mktemp "${TMPDIR:-/tmp}/mavio-remote-blob.XXXXXX"
  )" || fail "failed to create remote blob response file"
  codeowner_inventory_files+=("$blob_file")
  if ! gh api "repos/${repo}/git/blobs/${codeowners_blob_sha}" --jq '.' >"$blob_file" 2>/dev/null; then
    fail "failed to read ${repo}/git/blobs/${codeowners_blob_sha}"
  fi
  if ! EXPECTED_BLOB_SHA="$codeowners_blob_sha" \
    REMOTE_CODEOWNERS_SOURCE="${repo}/main ${codeowners_path}" \
    /usr/bin/ruby --disable=gems -rjson -rbase64 -rdigest/sha1 -e '
      document = JSON.parse(File.binread(ARGV.fetch(0)))
      expected = ENV.fetch("EXPECTED_BLOB_SHA")
      abort unless document.is_a?(Hash) &&
                   document["sha"] == expected &&
                   document["encoding"] == "base64" &&
                   document["content"].is_a?(String)
      encoded = document.fetch("content").gsub(/\s+/, "")
      content = Base64.strict_decode64(encoded)
      abort "#{ENV.fetch("REMOTE_CODEOWNERS_SOURCE")} CODEOWNERS must be smaller than 3 MiB" unless content.bytesize < 3 * 1024 * 1024
      actual = Digest::SHA1.hexdigest("blob #{content.bytesize}\0".b + content)
      abort unless actual == expected &&
                   !content.include?("\0") &&
                   content.dup.force_encoding(Encoding::UTF_8).valid_encoding?
      STDOUT.write(content)
    ' "$blob_file" >"$remote_codeowners_file"; then
    fail "${repo}/git/blobs/${codeowners_blob_sha} is malformed or content-mismatched"
  fi
}

verify_local_codeowners() {
  local codeowners_path="${repo_root}/.github/CODEOWNERS"
  [[ -e "$codeowners_path" || -L "$codeowners_path" ]] ||
    fail "missing local .github/CODEOWNERS under ${repo_root}"
  /usr/bin/ruby --disable=gems -e '
    stat = File.lstat(ARGV.fetch(0))
    exit(stat.file? && !stat.symlink? ? 0 : 1)
  ' "$codeowners_path" ||
    fail "local .github/CODEOWNERS must be a regular non-symlink file"

  verify_codeowners_body \
    ".github/CODEOWNERS" \
    ios_required_codeowner_paths \
    "$codeowners_path" \
    "must cover trust root" \
    "$codeowner_inventory_file" ||
    fail "local .github/CODEOWNERS has missing or overridden trust-root ownership"
}

verify_remote_codeowners() {
  local repo="$1"
  local required_array_name="$2"
  prepare_remote_codeowner_inventory "$repo"
  verify_codeowners_body \
    "${repo}/main .github/CODEOWNERS" \
    "$required_array_name" \
    "$remote_codeowners_file" \
    "must already cover trust root" \
    "$remote_codeowner_inventory_file" ||
    fail "${repo}/main .github/CODEOWNERS has missing or overridden trust-root ownership"
}

requires_github_actions_check() {
  local checks="$1"
  local required="$2"
  awk -F '\t' -v context="$required" -v source="$github_actions_app_id" '
    $1 == context && $2 == source && $3 == "true" { found = 1 }
    END { exit(found ? 0 : 1) }
  ' <<<"$checks"
}

verify_repo() {
  local repo="$1"
  local required_array_name="$2"
  local forbidden_array_name="$3"
  shift 3
  local required_contexts=()
  local forbidden_contexts=()
  set +u
  eval "required_contexts=(\"\${${required_array_name}[@]}\")"
  eval "forbidden_contexts=(\"\${${forbidden_array_name}[@]}\")"
  set -u

  protected="$(
    gh api "repos/${repo}/branches/main" --jq '.protected' 2>/dev/null ||
      fail "failed to read ${repo}/main; authenticate gh and ensure repository access"
  )"

  checks="$(classic_required_checks "$repo"; ruleset_required_checks "$repo")"
  contexts="$(check_contexts <<<"$checks")"
  up_to_date_branch="$(classic_requires_up_to_date_branch "$repo"; ruleset_requires_up_to_date_branch "$repo")"
  code_owner_reviews="$(classic_requires_code_owner_reviews "$repo"; ruleset_requires_code_owner_reviews "$repo")"

  if [[ "$protected" != "true" && -z "$checks" ]]; then
    fail "${repo}/main is not protected"
  fi

  if ((${#required_contexts[@]})); then
    for required in "${required_contexts[@]}"; do
      if ! requires_github_actions_check "$checks" "$required"; then
        fail "${repo}/main is missing required GitHub Actions check ${required} with up-to-date branch protection"
      fi
    done
  fi

  if ((${#forbidden_contexts[@]})); then
    for forbidden in "${forbidden_contexts[@]}"; do
      if grep -Fxq "$forbidden" <<<"$contexts"; then
        fail "${repo}/main must not require manual-only check ${forbidden}"
      fi
    done
  fi

  if ! grep -Fxq "true" <<<"$code_owner_reviews"; then
    fail "${repo}/main must require CODEOWNERS review"
  fi

  case "$repo" in
    LeoQingit/Mavio_iOS)
      verify_remote_codeowners "$repo" ios_required_codeowner_paths
      ;;
    LeoQingit/Mavio_Android|LeoQingit/MavioNetworkAndroid)
      verify_remote_codeowners "$repo" android_required_codeowner_paths
      ;;
  esac

  if ! grep -Fxq "true" <<<"$up_to_date_branch"; then
    fail "${repo}/main must require branches to be up to date before merge"
  fi
}

append_reachable_app_scripts
prepare_ios_codeowner_inventory
verify_local_codeowners
if ((local_codeowners_only)); then
  printf 'local CODEOWNERS trust roots verified\n'
  exit 0
fi

command -v gh >/dev/null 2>&1 || fail "GitHub CLI gh is required to verify branch protection"
verify_repo "LeoQingit/Mavio_iOS" ios_required_contexts ios_forbidden_contexts
verify_repo "LeoQingit/Mavio_Android" android_required_contexts empty_forbidden_contexts
verify_repo "LeoQingit/MavioNetworkAndroid" android_network_required_contexts empty_forbidden_contexts

printf 'branch protection verified\n'
