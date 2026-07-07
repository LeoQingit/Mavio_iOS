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
  "android-network-unit"
)

empty_forbidden_contexts=()

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

classic_required_contexts() {
  local repo="$1"
  local output
  if output="$(
    gh api "repos/${repo}/branches/main/protection/required_status_checks" \
      --jq '(.contexts[]?), (.checks[]?.context?)' 2>/dev/null
  )"; then
    printf '%s\n' "$output"
  fi
}

ruleset_required_contexts() {
  local repo="$1"
  local output
  if output="$(
    gh api "repos/${repo}/rulesets" --paginate \
      --jq '.[] |
        select(.target == "branch") |
        select((.enforcement // "disabled") != "disabled") |
        select((.conditions.ref_name.include // ["~ALL"]) | any(. == "~ALL" or . == "~DEFAULT_BRANCH" or . == "main" or . == "refs/heads/main")) |
        select((.conditions.ref_name.exclude // []) | all(. != "~ALL" and . != "~DEFAULT_BRANCH" and . != "main" and . != "refs/heads/main")) |
        .rules[]? |
        select(.type == "required_status_checks") |
        .parameters.required_status_checks[]?.context' 2>/dev/null
  )"; then
    printf '%s\n' "$output"
  fi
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

  contexts="$(classic_required_contexts "$repo"; ruleset_required_contexts "$repo")"

  if [[ "$protected" != "true" && -z "$contexts" ]]; then
    fail "${repo}/main is not protected"
  fi

  if ((${#required_contexts[@]})); then
    for required in "${required_contexts[@]}"; do
      if ! grep -Fxq "$required" <<<"$contexts"; then
        fail "${repo}/main is missing required check ${required}"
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
}

command -v gh >/dev/null 2>&1 || fail "GitHub CLI gh is required to verify branch protection"

verify_repo "LeoQingit/Mavio_iOS" ios_required_contexts ios_forbidden_contexts
verify_repo "LeoQingit/Mavio_Android" android_required_contexts empty_forbidden_contexts

printf 'branch protection verified\n'
