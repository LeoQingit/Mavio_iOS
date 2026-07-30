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
      [[ "$#" -ge 2 ]] || exit 96
      jq_query="${2:-}"
      shift 2
      ;;
    --paginate)
      shift
      ;;
    *)
      printf 'branch-protection verifier attempted a non-allowlisted GitHub API argument: %s\n' "$1" >&2
      exit 96
      shift
      ;;
  esac
done

if [[ -n "${GH_API_AUDIT_LOG:-}" ]]; then
  printf 'GET\t%s\n' "$endpoint" >>"$GH_API_AUDIT_LOG"
fi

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
  {"context":"App deterministic unit gate","integration_id":15368},
  {"context":"App coverage baseline","integration_id":15368},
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
Scripts/run-app-unit-tests.sh @LeoQingit
Scripts/run-app-unit-tests-tests.rb @LeoQingit
Scripts/run-app-coverage.sh @LeoQingit
Scripts/run-app-coverage-tests.rb @LeoQingit
Scripts/verify-app-unit-test-evidence.rb @LeoQingit
Scripts/verify-app-unit-test-evidence-tests.rb @LeoQingit
Scripts/summarize-app-coverage.rb @LeoQingit
Scripts/summarize-app-coverage-tests.rb @LeoQingit
Scripts/test-fixtures/app-coverage/** @LeoQingit
Scripts/capture-worktree-provenance.rb @LeoQingit
Scripts/capture-worktree-provenance-tests.rb @LeoQingit
Scripts/validate-app-unit-workflow.rb @LeoQingit
Scripts/validate-app-unit-workflow-tests.rb @LeoQingit
Scripts/validate-app-automation-plan.rb @LeoQingit
Scripts/validate-app-automation-plan-tests.rb @LeoQingit
docs/app-automation-test-inventory.json @LeoQingit
docs/app-automation-test-plan.md @LeoQingit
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

render_codeowners_for_mode() {
  if [[ "$mode" == "missing_remote_codeowners" ]]; then
    codeowners_for_repo | grep -v '^Mavio/Networking/'
  elif [[ "$mode" == "missing_remote_app_codeowner" ]]; then
    codeowners_for_repo | grep -v '^Scripts/run-app-unit-tests.sh '
  elif [[ "$mode" == "remote_codeowners_override" ]]; then
    codeowners_for_repo
    printf 'Scripts/** @OtherUser\n.github/** @OtherUser\n'
  elif [[ "$mode" == "remote_codeowners_extra_owner" ]]; then
    codeowners_for_repo
    printf 'Scripts/run-app-unit-tests.sh @LeoQingit @OtherUser\n'
  elif [[ "$mode" == "remote_codeowners_basename_override" ]]; then
    codeowners_for_repo
    printf '*.rb @OtherUser\n'
  elif [[ "$mode" == "remote_codeowners_workflow_exact_override" ]]; then
    codeowners_for_repo
    printf '.github/workflows/app-unit.yml @OtherUser\n'
  elif [[ "$mode" == "remote_codeowners_fixture_exact_override" ]]; then
    codeowners_for_repo
    printf 'Scripts/test-fixtures/app-coverage/empty.json @OtherUser\n'
  elif [[ "$mode" == "remote_ios_tree_exact_override" && "$(repo_kind)" == "ios" ]]; then
    codeowners_for_repo
    printf '.github/workflows/remote-only.yml @OtherUser\n'
  elif [[ "$mode" == "remote_android_child_override" && "$(repo_kind)" != "ios" ]]; then
    codeowners_for_repo
    printf 'mavio-app-networking/src/main/kotlin/com/mavio/AppClient.kt @OtherUser\n'
  elif [[ "$mode" == "remote_codeowners_gitlink_glob_only" ]]; then
    codeowners_for_repo | grep -v '^Packages/MavioNetwork @LeoQingit$'
    printf 'Packages/MavioNetwork/** @LeoQingit\n'
  elif [[ "$mode" == "remote_codeowners_global_owner" ]]; then
    printf '* @LeoQingit\n'
  elif [[ "$mode" == "remote_codeowners_oversized" ]]; then
    dd if=/dev/zero bs=3145728 count=1 2>/dev/null | tr '\0' x
  else
    codeowners_for_repo
  fi
}

commit_sha_for_repo() {
  case "$(repo_kind)" in
    ios) printf '1111111111111111111111111111111111111111' ;;
    android) printf '4444444444444444444444444444444444444444' ;;
    android_network) printf '7777777777777777777777777777777777777777' ;;
  esac
}

tree_sha_for_repo() {
  case "$(repo_kind)" in
    ios) printf '2222222222222222222222222222222222222222' ;;
    android) printf '5555555555555555555555555555555555555555' ;;
    android_network) printf '8888888888888888888888888888888888888888' ;;
  esac
}

codeowners_blob_sha() {
  render_codeowners_for_mode | git hash-object --stdin
}

tree_for_repo() {
  tree_sha="$(tree_sha_for_repo)"
  codeowners_sha="$(codeowners_blob_sha)"
  case "$(repo_kind)" in
    ios)
      cat <<JSON
{
  "sha": "$tree_sha",
  "truncated": false,
  "tree": [
    {"path":".github","mode":"040000","type":"tree","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":".github/CODEOWNERS","mode":"100644","type":"blob","sha":"$codeowners_sha"},
    {"path":".github/workflows/app-unit.yml","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":".github/workflows/remote-only.yml","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":".github/network-ci/android-ref.txt","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"Mavio.xcodeproj/project.pbxproj","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"Scripts/test-fixtures/app-coverage/empty.json","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"Packages/MavioNetwork","mode":"160000","type":"commit","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}
  ]
}
JSON
      ;;
    android|android_network)
      cat <<JSON
{
  "sha": "$tree_sha",
  "truncated": false,
  "tree": [
    {"path":".github/CODEOWNERS","mode":"100644","type":"blob","sha":"$codeowners_sha"},
    {"path":".github/workflows/network-unit.yml","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"Scripts/validate-network-ci.sh","mode":"100755","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"mavio-app-networking/src/main/kotlin/com/mavio/AppClient.kt","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"mavio-network/src/main/kotlin/com/mavio/NetworkClient.kt","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    {"path":"mavio-app-networking/gradle.lockfile","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}
  ]
}
JSON
      ;;
  esac
}

json_for_endpoint() {
  case "$endpoint" in
    repos/*/codeowners/errors\?ref=*)
      expected_ref="$(commit_sha_for_repo)"
      requested_ref="${endpoint##*ref=}"
      [[ "$requested_ref" == "$expected_ref" ]] || {
        printf 'CODEOWNERS errors request was not bound to immutable commit %s: %s\n' \
          "$expected_ref" "$endpoint" >&2
        exit 98
      }
      case "$mode" in
        remote_codeowners_errors_denied)
          exit 1
          ;;
        remote_codeowners_errors_malformed)
          printf '{"errors":"not-an-array"}\n'
          ;;
        remote_codeowners_errors_nonempty)
          printf '{"errors":[{"line":1,"column":1,"kind":"Invalid pattern","message":"Invalid pattern"}]}\n'
          ;;
        *)
          printf '{"errors":[]}\n'
          ;;
      esac
      ;;
    repos/*/git/ref/heads/main)
      commit_sha="$(commit_sha_for_repo)"
      if [[ "$mode" == "remote_snapshot_missing_sha" ]]; then
        printf '{"ref":"refs/heads/main","object":{"type":"commit"}}\n'
      else
        printf '{"ref":"refs/heads/main","object":{"type":"commit","sha":"%s"}}\n' "$commit_sha"
      fi
      ;;
    repos/*/git/commits/*)
      commit_sha="$(commit_sha_for_repo)"
      tree_sha="$(tree_sha_for_repo)"
      [[ "$mode" == "remote_snapshot_commit_mismatch" ]] &&
        commit_sha="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
      printf '{"sha":"%s","tree":{"sha":"%s"}}\n' "$commit_sha" "$tree_sha"
      ;;
    repos/*/git/trees/*\?recursive=1)
      case "$mode" in
        remote_tree_denied)
          exit 1
          ;;
        remote_tree_truncated)
          printf '{"sha":"%s","truncated":true,"tree":[]}\n' "$(tree_sha_for_repo)"
          ;;
        remote_tree_malformed)
          printf '{"sha":"%s","truncated":false,"tree":"not-an-array"}\n' "$(tree_sha_for_repo)"
          ;;
        *)
          tree_json="$(tree_for_repo)"
          case "$mode" in
            remote_tree_top_sha_mismatch)
              jq -c '.sha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' <<<"$tree_json"
              ;;
            remote_tree_entry_missing_sha)
              jq -c 'del(.tree[1].sha)' <<<"$tree_json"
              ;;
            remote_tree_wrong_type_mode)
              jq -c '.tree[1].mode = "040000"' <<<"$tree_json"
              ;;
            remote_codeowners_symlink)
              jq -c '(.tree[] | select(.path == ".github/CODEOWNERS") | .mode) = "120000"' <<<"$tree_json"
              ;;
            remote_tree_leading_slash)
              jq -c '.tree += [{"path":"/bad","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]' <<<"$tree_json"
              ;;
            remote_tree_trailing_slash)
              jq -c '.tree += [{"path":"bad/","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]' <<<"$tree_json"
              ;;
            remote_tree_dot_component)
              jq -c '.tree += [{"path":"bad/./file","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]' <<<"$tree_json"
              ;;
            remote_tree_dotdot_component)
              jq -c '.tree += [{"path":"bad/../file","mode":"100644","type":"blob","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]' <<<"$tree_json"
              ;;
            remote_tree_duplicate_path)
              jq -c '.tree += [.tree[1]]' <<<"$tree_json"
              ;;
            *)
              printf '%s\n' "$tree_json"
              ;;
          esac
          ;;
      esac
      ;;
    repos/*/git/blobs/*)
      blob_sha="$(codeowners_blob_sha)"
      blob_encoding="base64"
      [[ "$mode" == "remote_blob_sha_mismatch" ]] &&
        blob_sha="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
      [[ "$mode" == "remote_blob_encoding_mismatch" ]] &&
        blob_encoding="utf-8"
      printf '{"sha":"%s","encoding":"%s","content":"' "$blob_sha" "$blob_encoding"
      if [[ "$mode" == "remote_blob_content_mismatch" ]]; then
        printf 'tampered\n' | base64 | tr -d '\n'
      elif [[ "$mode" == "remote_blob_invalid_base64" ]]; then
        printf '%s' '%%%'
      else
        render_codeowners_for_mode | base64 | tr -d '\n'
      fi
      printf '"}\n'
      ;;
    repos/*/contents/.github/CODEOWNERS?ref=main)
      if [[ "$mode" == "missing_remote_codeowners" ]]; then
        content="$(codeowners_for_repo | grep -v '^Mavio/Networking/' | base64 | tr -d '\n')"
      elif [[ "$mode" == "missing_remote_app_codeowner" ]]; then
        content="$(codeowners_for_repo | grep -v '^Scripts/run-app-unit-tests.sh ' | base64 | tr -d '\n')"
      elif [[ "$mode" == "remote_codeowners_override" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf 'Scripts/** @OtherUser\n'
            printf '.github/** @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_extra_owner" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf 'Scripts/run-app-unit-tests.sh @LeoQingit @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_basename_override" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf '*.rb @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_workflow_exact_override" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf '.github/workflows/app-unit.yml @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_codeowners_fixture_exact_override" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf 'Scripts/test-fixtures/app-coverage/empty.json @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_ios_tree_exact_override" && "$(repo_kind)" == "ios" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf '.github/workflows/remote-only.yml @OtherUser\n'
          } | base64 | tr -d '\n'
        )"
      elif [[ "$mode" == "remote_android_child_override" && "$(repo_kind)" != "ios" ]]; then
        content="$(
          {
            codeowners_for_repo
            printf 'mavio-app-networking/src/main/kotlin/com/mavio/AppClient.kt @OtherUser\n'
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
        ruleset_active|evaluate_ruleset_only|ruleset_excludes_main_glob|ruleset_detail_disabled)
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
          printf '{"strict":true,"contexts":["Cross-platform real backend"],"checks":[{"context":"App deterministic unit gate","app_id":15368},{"context":"App coverage baseline","app_id":15368},{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368},{"context":"android-network-ci-configuration","app_id":15368},{"context":"android-network-unit","app_id":15368}]}\n'
          ;;
        missing_app_context)
          case "$(repo_kind)" in
            ios)
              printf '{"strict":true,"contexts":[],"checks":[{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368}]}\n'
              ;;
            android|android_network)
              printf '{"strict":true,"contexts":[],"checks":[{"context":"android-network-ci-configuration","app_id":15368},{"context":"android-network-unit","app_id":15368}]}\n'
              ;;
          esac
          ;;
        *)
          case "$(repo_kind)" in
            ios)
              printf '{"strict":true,"contexts":[],"checks":[{"context":"App deterministic unit gate","app_id":15368},{"context":"App coverage baseline","app_id":15368},{"context":"Network CI config gate","app_id":15368},{"context":"iOS unit gate","app_id":15368},{"context":"iOS coverage artifacts","app_id":15368},{"context":"Android JVM unit gate","app_id":15368}]}\n'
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
        missing_codeowners_review|ruleset_active|evaluate_ruleset_only|ruleset_excludes_main_glob|ruleset_detail_disabled)
          printf '{"require_code_owner_reviews":false}\n'
          ;;
        *)
          printf '{"require_code_owner_reviews":true}\n'
          ;;
      esac
      ;;
    repos/*/rulesets/[0-9]*)
      if [[ "$mode" == "ruleset_active" || "$mode" == "evaluate_ruleset_only" || "$mode" == "split_strict_source" || "$mode" == "ruleset_excludes_main_glob" || "$mode" == "ruleset_detail_disabled" ]]; then
        if [[ "$mode" == "split_strict_source" ]]; then
          checks='[{"context":"Unrelated strict check","integration_id":15368}]'
        else
          checks="$(checks_for_repo)"
        fi
        excludes='[]'
        [[ "$mode" == "ruleset_excludes_main_glob" ]] && excludes='["refs/heads/m*"]'
        detail_enforcement="active"
        [[ "$mode" == "evaluate_ruleset_only" ]] && detail_enforcement="evaluate"
        [[ "$mode" == "ruleset_detail_disabled" ]] && detail_enforcement="disabled"
        cat <<JSON
{
  "id": 101,
  "target": "branch",
  "enforcement": "$detail_enforcement",
  "conditions": {
    "ref_name": {
      "include": ["refs/heads/*"],
      "exclude": $excludes
    }
  },
  "rules": [
    {
      "type": "required_status_checks",
      "parameters": {
        "required_status_checks": $checks,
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
JSON
      else
        printf 'unexpected ruleset detail read in mode %s\n' "$mode" >&2
        exit 2
      fi
      ;;
    repos/*/rulesets)
      if [[ "$mode" == "rulesets_denied" ]]; then
        exit 1
      fi
      if [[ "$mode" == "ruleset_active" || "$mode" == "evaluate_ruleset_only" || "$mode" == "split_strict_source" || "$mode" == "ruleset_excludes_main_glob" || "$mode" == "ruleset_detail_disabled" ]]; then
        enforcement="active"
        [[ "$mode" == "evaluate_ruleset_only" ]] && enforcement="evaluate"
        cat <<JSON
[
  {
    "id": 101,
    "name": "main merge gate",
    "source_type": "Repository",
    "source": "LeoQingit/example",
    "enforcement": "$enforcement"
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

if [[ -n "$jq_query" ]]; then
  json_for_endpoint | jq -r "$jq_query"
else
  json_for_endpoint
fi
GH
chmod +x "$tmpdir/bin/gh"

run_verifier() {
  PATH="$tmpdir/bin:$PATH" \
    MOCK_BRANCH_PROTECTION_MODE="$1" \
    GH_API_AUDIT_LOG="$tmpdir/gh-api-audit.log" \
    bash "$VERIFIER" 2>&1
}

local_repo="$tmpdir/local-repo"
mkdir -p \
  "$local_repo/.github/workflows" \
  "$local_repo/Scripts" \
  "$local_repo/Scripts/test-fixtures/app-coverage/valid/deep/nested" \
  "$local_repo/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke"
cp "$ROOT/.github/workflows/app-unit.yml" "$local_repo/.github/workflows/app-unit.yml"
cp "$ROOT/Scripts/run-app-unit-tests.sh" "$local_repo/Scripts/run-app-unit-tests.sh"
cp "$ROOT/Scripts/run-app-coverage.sh" "$local_repo/Scripts/run-app-coverage.sh"
printf '{}\n' >"$local_repo/Scripts/test-fixtures/app-coverage/valid/summary.json"
printf '{}\n' >"$local_repo/Scripts/test-fixtures/app-coverage/valid/deep/nested/summary.deepfixture"
printf 'fixture\n' >"$local_repo/Scripts/test-fixtures/app-coverage/valid/axxxb"
printf '{}\n' >"$local_repo/Scripts/test-fixtures/app-coverage/empty.json"
printf 'let smoke = true\n' >"$local_repo/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift"
special_fixture_path=$'Scripts/test-fixtures/app-coverage/valid/line\nbreak.fixture-special'
printf '{}\n' >"$local_repo/$special_fixture_path"
git -C "$local_repo" init -q
git -C "$local_repo" add -A

app_required_codeowner_paths=(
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
)

reset_local_codeowners() {
  cp "$ROOT/.github/CODEOWNERS" "$local_repo/.github/CODEOWNERS"
}

run_local_verifier() {
  bash "$VERIFIER" --root "$local_repo" --local-codeowners-only 2>&1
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

expect_mock_api_arguments_rejected() {
  local output status
  set +e
  output="$(
    PATH="$tmpdir/bin:$PATH" \
      gh api "repos/LeoQingit/Mavio_iOS/branches/main" "$@" 2>&1
  )"
  status="$?"
  set -e
  [[ "$status" -eq 96 ]] ||
    fail "expected mock GitHub API to reject arguments '$*', got status $status: $output"
}

expect_all_write_capable_gh_argument_forms_rejected() {
  expect_mock_api_arguments_rejected --method POST
  expect_mock_api_arguments_rejected --method=POST
  expect_mock_api_arguments_rejected -X POST
  expect_mock_api_arguments_rejected -XPOST
  expect_mock_api_arguments_rejected -f key=value
  expect_mock_api_arguments_rejected -f=key=value
  expect_mock_api_arguments_rejected --raw-field key=value
  expect_mock_api_arguments_rejected --raw-field=key=value
  expect_mock_api_arguments_rejected -F key=value
  expect_mock_api_arguments_rejected -Fkey=value
  expect_mock_api_arguments_rejected --field key=value
  expect_mock_api_arguments_rejected --field=key=value
  expect_mock_api_arguments_rejected --input payload.json
  expect_mock_api_arguments_rejected --input=payload.json
}

expect_local_codeowners_success() {
  local output
  output="$(run_local_verifier)" ||
    fail "expected local CODEOWNERS verification to pass, got: $output"
  [[ "$output" == *"local CODEOWNERS trust roots verified"* ]] ||
    fail "expected local CODEOWNERS success marker, got: $output"
}

expect_each_app_codeowner_path_fail_closed() {
  local path mode output status filtered
  for path in "${app_required_codeowner_paths[@]}"; do
    for mode in deletion override extra-owner; do
      reset_local_codeowners
      if [[ "$mode" == "deletion" ]]; then
        filtered="$local_repo/.github/CODEOWNERS.filtered"
        awk -v required="$path" '$1 != required { print }' \
          "$local_repo/.github/CODEOWNERS" >"$filtered"
        mv "$filtered" "$local_repo/.github/CODEOWNERS"
      elif [[ "$mode" == "override" ]]; then
        printf '%s @OtherUser\n' "$path" >>"$local_repo/.github/CODEOWNERS"
      else
        printf '%s @LeoQingit @OtherUser\n' "$path" >>"$local_repo/.github/CODEOWNERS"
      fi

      set +e
      output="$(run_local_verifier)"
      status="$?"
      set -e
      [[ "$status" -ne 0 ]] ||
        fail "expected local CODEOWNERS $mode of $path to fail"
      [[ "$output" == *"must cover trust root $path"* ]] ||
        fail "expected local CODEOWNERS $mode failure for $path, got: $output"
    done
  done
}

expect_new_runner_dependency_requires_codeownership() {
  local output status
  reset_local_codeowners
  printf '\n\"$SCRIPT_DIR/new-direct-helper.rb\"\n' >>"$local_repo/Scripts/run-app-coverage.sh"
  printf '#!/usr/bin/env ruby\n' >"$local_repo/Scripts/new-direct-helper.rb"

  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 ]] ||
    fail "expected a new canonical runner dependency without CODEOWNERS coverage to fail"
  [[ "$output" == *"must cover trust root Scripts/new-direct-helper.rb"* ]] ||
    fail "expected new runner dependency failure, got: $output"
}

expect_recursive_requirement_rejects_single_level_glob() {
  local output status narrowed
  reset_local_codeowners
  narrowed="$local_repo/.github/CODEOWNERS.narrowed"
  awk '
    $1 == "Scripts/test-fixtures/app-coverage/**" {
      print "Scripts/test-fixtures/app-coverage/* @LeoQingit"
      next
    }
    { print }
  ' "$local_repo/.github/CODEOWNERS" >"$narrowed"
  mv "$narrowed" "$local_repo/.github/CODEOWNERS"

  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 ]] ||
    fail "expected a single-level CODEOWNERS glob to fail recursive trust-root coverage"
  [[ "$output" == *"must cover trust root Scripts/test-fixtures/app-coverage/**"* ]] ||
    fail "expected recursive trust-root failure, got: $output"
}

expect_codeowners_suffix_failure() {
  local rule="$1"
  local expected_path="$2"
  local output status
  reset_local_codeowners
  printf '%s\n' "$rule" >>"$local_repo/.github/CODEOWNERS"

  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 ]] ||
    fail "expected CODEOWNERS suffix '$rule' to override a trust root"
  [[ "$output" == *"must cover trust root $expected_path"* ]] ||
    fail "expected CODEOWNERS suffix '$rule' failure for $expected_path, got: $output"
}

expect_codeowners_suffix_success() {
  local rule="$1"
  local output
  reset_local_codeowners
  printf '%s\n' "$rule" >>"$local_repo/.github/CODEOWNERS"
  output="$(run_local_verifier)" ||
    fail "expected CODEOWNERS suffix '$rule' not to override trust roots, got: $output"
}

expect_github_codeowners_pattern_semantics() {
  expect_codeowners_suffix_failure "*.rb @OtherUser" "Scripts/validate-network-ci-config.rb"
  expect_codeowners_suffix_failure "*.sh @OtherUser" "Scripts/run-network-unit-tests.sh"
  expect_codeowners_suffix_failure "*.json @OtherUser" "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_failure "Scripts @OtherUser" "Scripts/validate-network-ci-config.rb"
  expect_codeowners_suffix_failure "Scripts/ @OtherUser" "Scripts/validate-network-ci-config.rb"
  expect_codeowners_suffix_failure "app-coverage/ @OtherUser" "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_failure "**/app-coverage/** @OtherUser" "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_failure "/Scripts/*.sh @OtherUser" "Scripts/run-network-unit-tests.sh"
  expect_codeowners_suffix_failure "/.github/CODEOWNERS @OtherUser" ".github/CODEOWNERS"
  expect_codeowners_suffix_failure "*.rb @LeoQingit @OtherUser" "Scripts/validate-network-ci-config.rb"
  expect_codeowners_suffix_success "/*.rb @OtherUser"
  expect_codeowners_suffix_success '\#*.rb @OtherUser'
  expect_codeowners_suffix_success "*.rb @LeoQingit # @OtherUser"
  expect_codeowners_suffix_success "***.rb @OtherUser"
  expect_codeowners_suffix_success "****.sh @OtherUser"
  expect_codeowners_suffix_success "a***b @OtherUser"
  expect_codeowners_suffix_failure "**/app-unit.yml @OtherUser" ".github/workflows/**"
  expect_codeowners_suffix_failure "Scripts/**/empty.json @OtherUser" "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_success "Scripts/***/empty.json @OtherUser"
  expect_codeowners_suffix_success "Scripts/***/valid/****/summary.deepfixture @OtherUser"
  expect_codeowners_suffix_success "!Scripts/run-app-unit-tests.sh @OtherUser"
  expect_codeowners_suffix_success "*.r[b] @OtherUser"
}

pad_local_codeowners_to_size() {
  local target="$1"
  local current remaining
  current="$(wc -c <"$local_repo/.github/CODEOWNERS" | tr -d '[:space:]')"
  remaining=$((target - current))
  [[ "$remaining" -gt 1 ]] ||
    fail "CODEOWNERS size fixture base unexpectedly exceeds target $target"
  printf '#' >>"$local_repo/.github/CODEOWNERS"
  dd if=/dev/zero bs=$((remaining - 1)) count=1 2>/dev/null |
    tr '\0' x >>"$local_repo/.github/CODEOWNERS"
}

expect_codeowners_size_boundary() {
  local output status
  reset_local_codeowners
  pad_local_codeowners_to_size $((3 * 1024 * 1024 - 1))
  output="$(run_local_verifier)" ||
    fail "expected CODEOWNERS one byte below 3 MiB to pass, got: $output"

  reset_local_codeowners
  pad_local_codeowners_to_size $((3 * 1024 * 1024))
  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 ]] ||
    fail "expected CODEOWNERS at 3 MiB to fail closed"
  [[ "$output" == *"must be smaller than 3 MiB"* ]] ||
    fail "expected CODEOWNERS size-limit failure, got: $output"
}

expect_local_codeowners_content_and_file_type_fail_closed() {
  local codeowners="$local_repo/.github/CODEOWNERS"
  local output status

  reset_local_codeowners
  printf '\0' >>"$codeowners"
  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 && "$output" == *"must not contain NUL"* ]] ||
    fail "expected local CODEOWNERS NUL rejection, got: $output"

  reset_local_codeowners
  printf '\377' >>"$codeowners"
  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  [[ "$status" -ne 0 && "$output" == *"must be valid UTF-8"* ]] ||
    fail "expected local CODEOWNERS invalid UTF-8 rejection, got: $output"

  reset_local_codeowners
  mv "$codeowners" "$codeowners.regular"
  ln -s CODEOWNERS.regular "$codeowners"
  set +e
  output="$(run_local_verifier)"
  status="$?"
  set -e
  unlink "$codeowners"
  mv "$codeowners.regular" "$codeowners"
  [[ "$status" -ne 0 && "$output" == *"must be a regular non-symlink file"* ]] ||
    fail "expected local CODEOWNERS symlink rejection, got: $output"
}

expect_recursive_inventory_exact_overrides_fail_closed() {
  expect_codeowners_suffix_failure \
    ".github/workflows/app-unit.yml @OtherUser" \
    ".github/workflows/**"
  expect_codeowners_suffix_failure \
    "Scripts/test-fixtures/app-coverage/valid/summary.json @OtherUser" \
    "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_failure \
    "Scripts/test-fixtures/app-coverage/valid/deep/nested/summary.deepfixture @OtherUser" \
    "Scripts/test-fixtures/app-coverage/**"
  expect_codeowners_suffix_failure \
    "*.fixture-special @OtherUser" \
    "Scripts/test-fixtures/app-coverage/**"
}

expect_directory_inventory_exact_overrides_fail_closed() {
  expect_codeowners_suffix_failure \
    "Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift @OtherUser" \
    "Tools/MavioBackendSmoke"
}

reset_local_codeowners
expect_local_codeowners_success
expect_each_app_codeowner_path_fail_closed
expect_recursive_requirement_rejects_single_level_glob
expect_github_codeowners_pattern_semantics
expect_recursive_inventory_exact_overrides_fail_closed
expect_directory_inventory_exact_overrides_fail_closed
expect_codeowners_size_boundary
expect_local_codeowners_content_and_file_type_fail_closed
expect_new_runner_dependency_requires_codeownership
expect_all_write_capable_gh_argument_forms_rejected
expect_success happy
expect_success ruleset_active
expect_failure ruleset_excludes_main_glob "missing required GitHub Actions check App deterministic unit gate"
expect_failure ruleset_detail_disabled "missing required GitHub Actions check App deterministic unit gate"
expect_failure missing_app_context "missing required GitHub Actions check App deterministic unit gate"
expect_failure evaluate_ruleset_only "main is not protected"
expect_failure wrong_app_id "missing required GitHub Actions check"
expect_failure stale_base_allowed "with up-to-date branch protection"
expect_failure split_strict_source "with up-to-date branch protection"
expect_failure missing_codeowners_review "must require CODEOWNERS review"
expect_failure missing_remote_codeowners "main .github/CODEOWNERS must already cover trust root"
expect_failure missing_remote_app_codeowner "main .github/CODEOWNERS must already cover trust root Scripts/run-app-unit-tests.sh"
expect_failure remote_codeowners_override "main .github/CODEOWNERS must already cover trust root"
expect_failure remote_codeowners_extra_owner "main .github/CODEOWNERS must already cover trust root Scripts/run-app-unit-tests.sh"
expect_failure remote_codeowners_basename_override "main .github/CODEOWNERS must already cover trust root Scripts/validate-network-ci-config.rb"
expect_failure remote_codeowners_workflow_exact_override "main .github/CODEOWNERS must already cover trust root .github/workflows/**"
expect_failure remote_codeowners_fixture_exact_override "main .github/CODEOWNERS must already cover trust root Scripts/test-fixtures/app-coverage/**"
expect_failure remote_ios_tree_exact_override "main .github/CODEOWNERS must already cover trust root .github/workflows/**"
expect_failure remote_android_child_override "main .github/CODEOWNERS must already cover trust root mavio-app-networking/src/**"
expect_failure remote_tree_truncated "remote main tree is truncated or malformed"
expect_failure remote_tree_denied "failed to read LeoQingit/Mavio_iOS/git/trees/"
expect_failure remote_tree_malformed "remote main tree is truncated or malformed"
expect_failure remote_snapshot_missing_sha "immutable ref is malformed"
expect_failure remote_snapshot_commit_mismatch "is malformed or mismatched"
expect_failure remote_codeowners_errors_denied "failed to read LeoQingit/Mavio_iOS/codeowners/errors at immutable commit"
expect_failure remote_codeowners_errors_malformed "codeowners/errors response is malformed or nonempty"
expect_failure remote_codeowners_errors_nonempty "codeowners/errors response is malformed or nonempty"
expect_failure remote_tree_top_sha_mismatch "remote main tree is truncated or malformed"
expect_failure remote_tree_entry_missing_sha "remote main tree is truncated or malformed"
expect_failure remote_tree_wrong_type_mode "remote main tree is truncated or malformed"
expect_failure remote_codeowners_symlink "remote main tree is truncated or malformed"
expect_failure remote_tree_leading_slash "remote main tree is truncated or malformed"
expect_failure remote_tree_trailing_slash "remote main tree is truncated or malformed"
expect_failure remote_tree_dot_component "remote main tree is truncated or malformed"
expect_failure remote_tree_dotdot_component "remote main tree is truncated or malformed"
expect_failure remote_tree_duplicate_path "remote main tree is truncated or malformed"
expect_failure remote_blob_sha_mismatch "is malformed or content-mismatched"
expect_failure remote_blob_content_mismatch "is malformed or content-mismatched"
expect_failure remote_blob_encoding_mismatch "is malformed or content-mismatched"
expect_failure remote_blob_invalid_base64 "is malformed or content-mismatched"
expect_failure remote_codeowners_oversized "must be smaller than 3 MiB"
expect_failure remote_codeowners_gitlink_glob_only "main .github/CODEOWNERS must already cover trust root Packages/MavioNetwork"
expect_success remote_codeowners_global_owner
expect_failure forbidden_manual_check "must not require manual-only check Cross-platform real backend"
expect_failure rulesets_denied "failed to read LeoQingit/Mavio_iOS/rulesets"

[[ -s "$tmpdir/gh-api-audit.log" ]] ||
  fail "expected branch-protection verifier to perform audited GitHub API reads"
if awk -F '\t' '$1 != "GET" { exit 1 }' "$tmpdir/gh-api-audit.log"; then
  :
else
  fail "branch-protection verifier must use read-only GitHub API operations"
fi
if grep -Fq "/contents/" "$tmpdir/gh-api-audit.log"; then
  fail "branch-protection verifier must not mix mutable contents API reads into immutable remote snapshots"
fi

printf 'branch protection verifier probes passed\n'
