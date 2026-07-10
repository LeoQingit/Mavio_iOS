#!/usr/bin/env bash
set -euo pipefail

ios_required_contexts=(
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

ruleset_required_checks() {
  local repo="$1"
  local output
  output="$(
    gh api "repos/${repo}/rulesets" --paginate \
      --jq '.[] |
        select(.target == "branch") |
        select((.enforcement // "disabled") == "active") |
        select((.conditions.ref_name.include // ["~ALL"]) | any(. == "~ALL" or . == "~DEFAULT_BRANCH" or . == "main" or . == "refs/heads/main")) |
        select((.conditions.ref_name.exclude // []) | all(. != "~ALL" and . != "~DEFAULT_BRANCH" and . != "main" and . != "refs/heads/main")) |
        .rules[]? |
        select(.type == "required_status_checks") |
        .parameters.strict_required_status_checks_policy as $strict |
        .parameters.required_status_checks[]? |
        [.context, ((.integration_id // "any-source") | tostring), ($strict | tostring)] |
        @tsv' 2>/dev/null
  )" || fail "failed to read ${repo}/rulesets; authenticate gh with ruleset read access"
  printf '%s\n' "$output"
}

ruleset_requires_up_to_date_branch() {
  local repo="$1"
  local output
  output="$(
    gh api "repos/${repo}/rulesets" --paginate \
      --jq '.[] |
        select(.target == "branch") |
        select((.enforcement // "disabled") == "active") |
        select((.conditions.ref_name.include // ["~ALL"]) | any(. == "~ALL" or . == "~DEFAULT_BRANCH" or . == "main" or . == "refs/heads/main")) |
        select((.conditions.ref_name.exclude // []) | all(. != "~ALL" and . != "~DEFAULT_BRANCH" and . != "main" and . != "refs/heads/main")) |
        .rules[]? |
        select(.type == "required_status_checks") |
        select(.parameters.strict_required_status_checks_policy == true) |
        "true"' 2>/dev/null
  )" || fail "failed to read ${repo}/rulesets; authenticate gh with ruleset read access"
  printf '%s\n' "$output"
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
  local output
  output="$(
    gh api "repos/${repo}/rulesets" --paginate \
      --jq '.[] |
        select(.target == "branch") |
        select((.enforcement // "disabled") == "active") |
        select((.conditions.ref_name.include // ["~ALL"]) | any(. == "~ALL" or . == "~DEFAULT_BRANCH" or . == "main" or . == "refs/heads/main")) |
        select((.conditions.ref_name.exclude // []) | all(. != "~ALL" and . != "~DEFAULT_BRANCH" and . != "main" and . != "refs/heads/main")) |
        .rules[]? |
        select(.type == "pull_request") |
        select((.parameters.require_code_owner_review == true) or (.parameters.require_code_owner_reviews == true)) |
        "true"' 2>/dev/null
  )" || fail "failed to read ${repo}/rulesets; authenticate gh with ruleset read access"
  printf '%s\n' "$output"
}

check_contexts() {
  cut -f1
}

remote_codeowners_body() {
  local repo="$1"
  gh api "repos/${repo}/contents/.github/CODEOWNERS?ref=main" \
    --jq '.content | gsub("\n"; "") | @base64d' 2>/dev/null ||
      fail "failed to read ${repo}/main .github/CODEOWNERS; default branch must already protect trust-root changes"
}

verify_remote_codeowners() {
  local repo="$1"
  local required_array_name="$2"
  local required_paths=()
  set +u
  eval "required_paths=(\"\${${required_array_name}[@]}\")"
  set -u

  local body
  body="$(remote_codeowners_body "$repo")"
  CODEOWNERS_BODY="$body" ruby -e '
    repo = ARGV.shift
    trusted_owner = ARGV.shift
    required = ARGV
    body = ENV.fetch("CODEOWNERS_BODY")

    def codeowners_pattern_matches?(pattern, path)
      normalized_pattern = pattern.delete_prefix("/")
      normalized_path = path.delete_prefix("/")
      return true if normalized_pattern == normalized_path
      return true if normalized_pattern == "*"
      if normalized_pattern.end_with?("/")
        prefix = normalized_pattern.delete_suffix("/")
        return normalized_path.start_with?("#{prefix}/")
      end
      if normalized_pattern.end_with?("/**")
        prefix = normalized_pattern.delete_suffix("/**")
        return normalized_path.start_with?("#{prefix}/")
      end

      regex = "\\A" + Regexp.escape(normalized_pattern)
        .gsub("\\*\\*", ".*")
        .gsub("\\*", "[^/]*") + "\\z"
      normalized_path.match?(Regexp.new(regex))
    end

    rules = body.lines.map do |line|
      stripped = line.sub(/#.*/, "").strip
      next if stripped.empty?

      tokens = stripped.split(/\s+/)
      pattern = tokens.shift
      [pattern, tokens.include?(trusted_owner)]
    end.compact

    missing = required.reject do |path|
      effective_rule = rules.reverse.find { |pattern, _trusted| codeowners_pattern_matches?(pattern, path) }
      effective_rule&.last
    end

    unless missing.empty?
      abort "#{repo}/main .github/CODEOWNERS must already cover trust root #{missing.first}"
    end
  ' -- "$repo" "$trusted_codeowner" "${required_paths[@]}" ||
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

command -v gh >/dev/null 2>&1 || fail "GitHub CLI gh is required to verify branch protection"

verify_repo "LeoQingit/Mavio_iOS" ios_required_contexts ios_forbidden_contexts
verify_repo "LeoQingit/Mavio_Android" android_required_contexts empty_forbidden_contexts
verify_repo "LeoQingit/MavioNetworkAndroid" android_network_required_contexts empty_forbidden_contexts

printf 'branch protection verified\n'
