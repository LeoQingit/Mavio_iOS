#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERIFIER="$ROOT/Scripts/verify-branch-protection.sh"

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

[[ -f "$VERIFIER" ]] || fail "missing verifier: $VERIFIER"
command -v jq >/dev/null 2>&1 || fail "jq is required for branch-protection verifier probes"

tmpdir="$(mktemp -d)"
cleanup() {
  rm -rf "$tmpdir"
}
trap cleanup EXIT

mkdir -p "$tmpdir/bin"
cat >"$tmpdir/bin/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail

mode="${MOCK_BRANCH_PROTECTION_MODE:-happy}"
[[ "${1:-}" == "api" ]] || exit 2
shift
endpoint="${1:-}"
shift || true

jq_query=""
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --jq)
      jq_query="${2:-}"
      shift 2
      ;;
    --paginate)
      shift
      ;;
    *)
      shift
      ;;
  esac
done

repo_kind() {
  case "$endpoint" in
    repos/LeoQingit/Mavio_iOS/*)
      printf 'ios'
      ;;
    repos/LeoQingit/Mavio_Android/*)
      printf 'android'
      ;;
    repos/LeoQingit/MavioNetworkAndroid/*)
      printf 'android_network'
      ;;
    *)
      printf 'unexpected gh endpoint: %s\n' "$endpoint" >&2
      exit 2
      ;;
  esac
}

checks_for_repo() {
  case "$(repo_kind)" in
    ios)
      cat <<JSON
[
  {"context":"Network CI config gate","integration_id":15368},
  {"context":"iOS unit gate","integration_id":15368},
  {"context":"iOS coverage artifacts","integration_id":15368},
  {"context":"Android JVM unit gate","integration_id":15368}
]
JSON
      ;;
    android|android_network)
      cat <<JSON
[
  {"context":"android-network-ci-configuration","integration_id":15368},
  {"context":"android-network-unit","integration_id":15368}
]
JSON
      ;;
  esac
}

codeowners_for_repo() {
  case "$(repo_kind)" in
    ios)
      cat <<'CODEOWNERS'
.github/CODEOWNERS @LeoQingit
.github/workflows/** @LeoQingit
.github/network-ci/** @LeoQingit
Mavio.xcodeproj/** @LeoQingit
Mavio/App/AppSessionViewState.swift @LeoQingit
Mavio/App/ContentView.swift @LeoQingit
Mavio/Domain/UserCore.swift @LeoQingit
Mavio/Networking/** @LeoQingit
Mavio/Requests/** @LeoQingit
NetworkContractFixtures/** @LeoQingit
NetworkContractFixtures.sha256 @LeoQingit
Packages/MavioNetwork @LeoQingit
.gitmodules @LeoQingit
Scripts/validate-network-ci-config.rb @LeoQingit
Scripts/run-network-unit-tests.sh @LeoQingit
Scripts/run-network-coverage.sh @LeoQingit
Scripts/run-cross-platform-network-tests.sh @LeoQingit
Scripts/run-real-backend-tests.sh @LeoQingit
Scripts/verify-branch-protection.sh @LeoQingit
Scripts/verify-branch-protection-tests.sh @LeoQingit
Tools/MavioBackendSmoke @LeoQingit
CODEOWNERS
      ;;
    android|android_network)
      cat <<'CODEOWNERS'
.github/CODEOWNERS @LeoQingit
.github/workflows/** @LeoQingit
.github/network-ci/** @LeoQingit
.gitmodules @LeoQingit
Scripts/validate-*.sh @LeoQingit
Scripts/verify-branch-protection.sh @LeoQingit
Scripts/verify-branch-protection-tests.sh @LeoQingit
build.gradle.kts @LeoQingit
settings.gradle.kts @LeoQingit
gradle.properties @LeoQingit
gradlew @LeoQingit
gradlew.bat @LeoQingit
gradle/wrapper/** @LeoQingit
gradle/verification-metadata.xml @LeoQingit
mavio-app-networking/build.gradle.kts @LeoQingit
mavio-app-networking/src/** @LeoQingit
mavio-network @LeoQingit
mavio-network/build.gradle.kts @LeoQingit
mavio-network/gradlew @LeoQingit
mavio-network/gradlew.bat @LeoQingit
mavio-network/gradle/wrapper/** @LeoQingit
mavio-network/gradle/verification-metadata.xml @LeoQingit
mavio-android-test-host/** @LeoQingit
mavio-real-backend-test-support/build.gradle.kts @LeoQingit
mavio-real-backend-test-support/src/** @LeoQingit
**/gradle.lockfile @LeoQingit
CODEOWNERS
      ;;
  esac
}

json_for_endpoint() {
  case "$endpoint" in
    repos/*/contents/.github/CODEOWNERS?ref=main)
      if [[ "$mode" == "missing_remote_codeowners" ]]; then
        content="$(codeowners_for_repo | grep -v '^Mavio/Networking/' | base64 | tr -d '\n')"
      elif [[ "$mode" == "remote_codeowners_override" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf 'Scripts/** @OtherUser\n'
            printf '.github/** @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_gitlink_glob_only" ]]; then
        content="$(
          {
            codeowners_for_repo | grep -v '^Packages/MavioNetwork @LeoQingit$'
            printf 'Packages/MavioNetwork/** @LeoQingit\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_global_owner" ]]; then
        content="$(printf '* @LeoQingit\n' | base64 | tr -d '\n')"
      else
        content="$(codeowners_for_repo | base64 | tr -d '\n')"
      fi
      printf '{"content":"%s"}\n' "$content"
      ;;
    repos/*/branches/main)
      if [[ "$mode" == "evaluate_ruleset_only" ]]; then
        printf '{"protected":false}\n'
      else
        printf '{"protected":true}\n'
      fi
      ;;
    repos/*/branches/main/protection/required_status_checks)
      case "$mode" in
        ruleset_active|evaluate_ruleset_only)
          printf '{"contexts":[],"checks":[]}\n'
          ;;
        stale_base_allowed|split_strict_source)
          case "$(repo_kind)" in
            ios)
              printf '{"strict":false,"contexts":[],"checks":[{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368}]}\n'
              ;;
            android|android_network)
              printf '{"strict":false,"contexts":[],"checks":[{"context":"android-network-ci-configuration","app_id":15368},{"context":"android-network-unit","app_id":15368}]}\n'
              ;;
          esac
          ;;
        wrong_app_id)
          case "$(repo_kind)" in
            ios)
              printf '{"contexts":[],"checks":[{"context":"Network CI config gate","app_id":99999},{"context":"iOS unit gate","app_id":99999},{"context":"iOS coverage artifacts","app_id":99999},{"context":"Android JVM unit gate","app_id":99999}]}\n'
              ;;
            android|android_network)
              printf '{"contexts":[],"checks":[{"context":"android-network-ci-configuration","app_id":99999},{"context":"android-network-unit","app_id":99999}]}\n'
              ;;
          esac
          ;;
        forbidden_manual_check)
          printf '{"strict":true,"contexts":["Cross-platform real backend"],"checks":[{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368},{"context":"android-network-ci-configuration","app_id":15368},{"context":"android-network-unit","app_id":15368}]}\n'
          ;;
        *)
          case "$(repo_kind)" in
            ios)
              printf '{"strict":true,"contexts":[],"checks":[{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368}]}\n'
              ;;
            android|android_network)
              printf '{"strict":true,"contexts":[],"checks":[{"context":"android-network-ci-configuration","app_id":15368},{"context":"android-network-unit","app_id":15368}]}\n'
              ;;
          esac
          ;;
      esac
      ;;
    repos/*/branches/main/protection/required_pull_request_reviews)
      case "$mode" in
        missing_codeowners_review|ruleset_active|evaluate_ruleset_only)
          printf '{"require_code_owner_reviews":false}\n'
          ;;
        *)
          printf '{"require_code_owner_reviews":true}\n'
          ;;
      esac
      ;;
    repos/*/rulesets)
      if [[ "$mode" == "rulesets_denied" ]]; then
        exit 1
      fi
      if [[ "$mode" == "ruleset_active" || "$mode" == "evaluate_ruleset_only" || "$mode" == "split_strict_source" ]]; then
        enforcement="active"
        [[ "$mode" == "evaluate_ruleset_only" ]] && enforcement="evaluate"
        if [[ "$mode" == "split_strict_source" ]]; then
          checks='[{"context":"Unrelated strict check","integration_id":15368}]'
        else
          checks="$(checks_for_repo)"
        fi
        cat <<JSON
[
  {
    "target": "branch",
    "enforcement": "$enforcement",
    "conditions": {
      "ref_name": {
        "include": ["main"],
        "exclude": []
      }
    },
    "rules": [
      {
        "type": "required_status_checks",
        "parameters": {
          "required_status_checks": $checks
          ,
          "strict_required_status_checks_policy": true
        }
      },
      {
        "type": "pull_request",
        "parameters": {
          "require_code_owner_review": true
        }
      }
    ]
  }
]
JSON
      else
        printf '[]\n'
      fi
      ;;
    *)
      printf 'unexpected gh endpoint: %s\n' "$endpoint" >&2
      exit 2
      ;;
  esac
}

json="$(json_for_endpoint)"
if [[ -n "$jq_query" ]]; then
  jq -r "$jq_query" <<<"$json"
else
  printf '%s\n' "$json"
fi
GH
chmod +x "$tmpdir/bin/gh"

run_verifier() {
  PATH="$tmpdir/bin:$PATH" MOCK_BRANCH_PROTECTION_MODE="$1" bash "$VERIFIER" 2>&1
}

expect_success() {
  local mode="$1" output
  output="$(run_verifier "$mode")" ||
    fail "expected verifier mode $mode to pass, got: $output"
  [[ "$output" == *"branch protection verified"* ]] ||
    fail "expected verifier mode $mode to report success, got: $output"
}

expect_failure() {
  local mode="$1"
  local expected="$2"
  local output status
  set +e
  output="$(run_verifier "$mode")"
  status="$?"
  set -e
  [[ "$status" -ne 0 ]] ||
    fail "expected verifier mode $mode to fail"
  [[ "$output" == *"$expected"* ]] ||
    fail "expected verifier mode $mode failure to contain '$expected', got: $output"
}

expect_success happy
expect_success ruleset_active
expect_failure evaluate_ruleset_only "main is not protected"
expect_failure wrong_app_id "missing required GitHub Actions check"
expect_failure stale_base_allowed "with up-to-date branch protection"
expect_failure split_strict_source "with up-to-date branch protection"
expect_failure missing_codeowners_review "must require CODEOWNERS review"
expect_failure missing_remote_codeowners "main .github/CODEOWNERS must already cover trust root"
expect_failure remote_codeowners_override "main .github/CODEOWNERS must already cover trust root"
expect_failure remote_codeowners_gitlink_glob_only "main .github/CODEOWNERS must already cover trust root Packages/MavioNetwork"
expect_success remote_codeowners_global_owner
expect_failure forbidden_manual_check "must not require manual-only check Cross-platform real backend"
expect_failure rulesets_denied "failed to read LeoQingit/Mavio_iOS/rulesets"

printf 'branch protection verifier probes passed\n'
