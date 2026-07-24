#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
LOG_DIR="${MAVIO_APP_COVERAGE_LOG_DIR:-$IOS_REPO/.app-test-logs/coverage/$(date +%Y%m%d-%H%M%S)-$$}"
UNIT_LOG_DIR="$LOG_DIR/unit"
ARTIFACT_DIR="$LOG_DIR/artifacts"
UNIT_RUNNER="$SCRIPT_DIR/run-app-unit-tests.sh"
SUMMARIZER="$SCRIPT_DIR/summarize-app-coverage.rb"
PROVENANCE_TOOL="$SCRIPT_DIR/capture-worktree-provenance.rb"
INVENTORY_EVIDENCE="$IOS_REPO/docs/app-automation-test-inventory.json"
AUTOMATION_PLAN="$IOS_REPO/docs/app-automation-test-plan.md"
RESULT_BUNDLE="$UNIT_LOG_DIR/MavioTests/MavioTests.xcresult"
REPORT_JSON="$ARTIFACT_DIR/app-coverage.json"
REPORT_TEXT="$ARTIFACT_DIR/app-coverage.txt"
SUMMARY_JSON="$ARTIFACT_DIR/app-coverage-summary.json"
SUMMARY_TEXT="$ARTIFACT_DIR/app-coverage-summary.txt"
METADATA_JSON="$ARTIFACT_DIR/metadata.json"
METADATA_TEXT="$ARTIFACT_DIR/metadata.txt"
PROVENANCE_MANIFEST="$ARTIFACT_DIR/worktree-provenance.json"
POST_PROVENANCE_MANIFEST="$ARTIFACT_DIR/worktree-provenance-after.json"
UNIT_PREFLIGHT_MARKER="$UNIT_LOG_DIR/preflight/inventory-validation.success"
RUN_LOCK="$LOG_DIR/.app-coverage-run.lock"
RUN_LOCK_OWNED=0

cleanup_run_lock() {
  if [[ "$RUN_LOCK_OWNED" -eq 1 ]]; then
    rmdir "$RUN_LOCK" 2>/dev/null || true
  fi
}

[[ -x "$UNIT_RUNNER" ]] || { printf "error: missing executable canonical App unit runner: %s\n" "$UNIT_RUNNER" >&2; exit 1; }
[[ -f "$SUMMARIZER" ]] || { printf "error: missing App coverage summarizer: %s\n" "$SUMMARIZER" >&2; exit 1; }
[[ -f "$PROVENANCE_TOOL" ]] || { printf "error: missing worktree provenance tool: %s\n" "$PROVENANCE_TOOL" >&2; exit 1; }
if [[ -L "$LOG_DIR" ]]; then
  printf "error: coverage log directory must not be a symbolic link: %s\n" "$LOG_DIR" >&2
  exit 1
fi
if [[ -e "$LOG_DIR" ]]; then
  [[ -d "$LOG_DIR" ]] || { printf "error: coverage log path exists and is not a directory: %s\n" "$LOG_DIR" >&2; exit 1; }
  set +e
  existing_log_entry="$(/usr/bin/find "$LOG_DIR" -mindepth 1 -maxdepth 1 -print -quit)"
  find_status="$?"
  set -e
  [[ "$find_status" -eq 0 ]] || { printf "error: cannot inspect coverage log directory: %s\n" "$LOG_DIR" >&2; exit 1; }
  [[ -z "$existing_log_entry" ]] || { printf "error: coverage log directory must be empty: %s\n" "$LOG_DIR" >&2; exit 1; }
fi
mkdir -p "$LOG_DIR"
if ! mkdir "$RUN_LOCK"; then
  printf "error: coverage log directory is already owned by another run: %s\n" "$LOG_DIR" >&2
  exit 1
fi
RUN_LOCK_OWNED=1
trap cleanup_run_lock EXIT
mkdir -p "$ARTIFACT_DIR"

started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
started_epoch="$(date +%s)"
MAVIO_APP_TEST_LOG_DIR="$LOG_DIR/coverage-preflight" \
MAVIO_APP_ENABLE_COVERAGE=1 \
  "$UNIT_RUNNER" __validate_inventory
/usr/bin/ruby --disable=gems "$PROVENANCE_TOOL" \
  --repo-root "$IOS_REPO" \
  --output "$PROVENANCE_MANIFEST"
/usr/bin/ruby --disable=gems "$PROVENANCE_TOOL" \
  --repo-root "$IOS_REPO" \
  --validate "$PROVENANCE_MANIFEST"
inventory_metadata="$(
  /usr/bin/ruby --disable=gems -rjson -e '
    begin
      inventory_path = ARGV.fetch(0)
      plan_path = ARGV.fetch(1)
      {
        "inventory evidence" => inventory_path,
        "automation plan" => plan_path
      }.each do |label, path|
        abort "error: #{label} must not be a symbolic link" if File.symlink?(path)
        abort "error: #{label} must be an ordinary file" unless File.file?(path)
      end
      inventory = JSON.parse(File.read(inventory_path))
      abort "error: inventory schemaVersion must be 1" unless inventory["schemaVersion"] == 1
      fingerprint = inventory["sourceFingerprint"]
      unless fingerprint.is_a?(String) && fingerprint.match?(/\A[0-9a-f]{64}\z/)
        abort "error: inventory sourceFingerprint must be a lowercase SHA-256"
      end
      count = inventory["canonicalDeterministicCount"]
      unless count.is_a?(Integer) && count >= 0
        abort "error: inventory canonicalDeterministicCount must be a nonnegative integer"
      end
      plan = File.read(plan_path)
      plan_counts = plan.scan(/`canonicalDeterministicCount=([0-9][0-9,]*)`/).flatten
      abort "error: plan must record exactly one canonicalDeterministicCount" unless plan_counts.length == 1
      plan_count = Integer(plan_counts.fetch(0).delete(","), 10)
      unless plan_count == count
        abort "error: plan canonicalDeterministicCount does not match validated inventory"
      end
      puts [fingerprint, count].join("\t")
    rescue JSON::ParserError => error
      abort "error: inventory evidence JSON is malformed: #{error.message}"
    end
  ' "$INVENTORY_EVIDENCE" "$AUTOMATION_PLAN"
)"
IFS=$'\t' read -r inventory_source_fingerprint canonical_deterministic_count <<<"$inventory_metadata"
IFS=$'\t' read -r head_commit worktree_dirty worktree_digest < <(
  /usr/bin/ruby --disable=gems -rjson -e '
    provenance = JSON.parse(File.read(ARGV.fetch(0)))
    head = provenance.fetch("headCommit")
    dirty = provenance.fetch("worktreeDirty")
    digest = provenance.fetch("worktreeDigest")
    abort "invalid headCommit" unless head.match?(/\A[0-9a-f]{40,64}\z/)
    abort "invalid worktreeDirty" unless dirty == true || dirty == false
    abort "invalid worktreeDigest" unless digest.match?(/\A[0-9a-f]{64}\z/)
    puts [head, dirty, digest].join("\t")
  ' "$PROVENANCE_MANIFEST"
)
{
  printf "commit=%s\n" "$head_commit"
  printf "headCommit=%s\n" "$head_commit"
  printf "worktreeDirty=%s\n" "$worktree_dirty"
  printf "worktreeDigest=%s\n" "$worktree_digest"
  printf "worktreeProvenanceManifest=artifacts/worktree-provenance.json\n"
  printf "inventoryEvidencePath=docs/app-automation-test-inventory.json\n"
  printf "inventorySourceFingerprint=%s\n" "$inventory_source_fingerprint"
  printf "canonicalDeterministicCount=%s\n" "$canonical_deterministic_count"
  printf "startedAt=%s\n" "$started_at"
  printf "unitLogDirectory=%s\n" "$UNIT_LOG_DIR"
  printf "coverageResultBundle=%s\n" "$RESULT_BUNDLE"
} >"$METADATA_TEXT"

printf "Mavio whole-App coverage baseline collector\n"
printf "Repo: %s\n" "$IOS_REPO"
printf "Logs: %s\n" "$LOG_DIR"
printf "Commit: %s\n" "$head_commit"

set +e
MAVIO_APP_TEST_LOG_DIR="$UNIT_LOG_DIR" \
MAVIO_APP_ENABLE_COVERAGE=1 \
  "$UNIT_RUNNER"
unit_gate_status="$?"
set -e
unit_preflight_succeeded=false
[[ -f "$UNIT_PREFLIGHT_MARKER" ]] && unit_preflight_succeeded=true
if [[ "$unit_preflight_succeeded" == "true" ]]; then
  xcodebuild -version >"$ARTIFACT_DIR/xcode-version.txt"
  swift --version >"$ARTIFACT_DIR/swift-version.txt" 2>&1
fi

set +e
/usr/bin/ruby --disable=gems "$PROVENANCE_TOOL" \
  --repo-root "$IOS_REPO" \
  --output "$POST_PROVENANCE_MANIFEST"
provenance_status="$?"
if [[ "$provenance_status" -eq 0 ]]; then
  /usr/bin/ruby --disable=gems "$PROVENANCE_TOOL" \
    --repo-root "$IOS_REPO" \
    --validate "$POST_PROVENANCE_MANIFEST"
  provenance_status="$?"
fi
if [[ "$provenance_status" -eq 0 ]]; then
  /usr/bin/ruby --disable=gems "$PROVENANCE_TOOL" \
    --compare "$PROVENANCE_MANIFEST" \
    --against "$POST_PROVENANCE_MANIFEST"
  provenance_status="$?"
fi
set -e
provenance_stable=false
[[ "$provenance_status" -eq 0 ]] && provenance_stable=true

export_coverage() {
  if [[ ! -d "$RESULT_BUNDLE" ]] || [[ -z "$(find "$RESULT_BUNDLE" -mindepth 1 -print -quit)" ]]; then
    printf "error: canonical App unit runner did not preserve a non-empty result bundle at %s\n" "$RESULT_BUNDLE" >&2
    return 1
  fi

  xcrun xccov view --report --json "$RESULT_BUNDLE" >"$REPORT_JSON" || return 1
  [[ -s "$REPORT_JSON" ]] || { printf "error: xccov JSON report is empty\n" >&2; return 1; }
  xcrun xccov view --report "$RESULT_BUNDLE" >"$REPORT_TEXT" || return 1
  [[ -s "$REPORT_TEXT" ]] || { printf "error: xccov text report is empty\n" >&2; return 1; }

  /usr/bin/ruby --disable=gems "$SUMMARIZER" \
    --input "$REPORT_JSON" \
    --output "$SUMMARY_JSON" \
    --text-output "$SUMMARY_TEXT" \
    --repo-root "$IOS_REPO"
}

coverage_export_status=1
if [[ "$unit_preflight_succeeded" == "true" ]]; then
  set +e
  export_coverage
  coverage_export_status="$?"
  set -e
else
  printf "error: canonical App unit preflight did not produce a current success marker; coverage export skipped\n" >&2
fi
coverage_exported=false
[[ "$coverage_export_status" -eq 0 ]] && coverage_exported=true
evidence_accepted=false
if [[ "$unit_gate_status" -eq 0 && "$provenance_status" -eq 0 && "$coverage_export_status" -eq 0 ]]; then
  evidence_accepted=true
fi

finished_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
finished_epoch="$(date +%s)"
duration_seconds="$((finished_epoch - started_epoch))"
/usr/bin/ruby --disable=gems -rjson -e '
  provenance = JSON.parse(File.read(ARGV.fetch(8)))
  metadata = {
    "schemaVersion" => 2,
    "commit" => provenance.fetch("headCommit"),
    "headCommit" => provenance.fetch("headCommit"),
    "worktreeDirty" => provenance.fetch("worktreeDirty"),
    "worktreeDigest" => provenance.fetch("worktreeDigest"),
    "worktreeProvenanceManifest" => "artifacts/worktree-provenance.json",
    "postWorktreeProvenanceManifest" => "artifacts/worktree-provenance-after.json",
    "provenanceStatus" => Integer(ARGV.fetch(9)),
    "provenanceStable" => ARGV.fetch(10) == "true",
    "evidenceAccepted" => ARGV.fetch(11) == "true",
    "inventoryEvidencePath" => "docs/app-automation-test-inventory.json",
    "inventorySourceFingerprint" => ARGV.fetch(12),
    "canonicalDeterministicCount" => Integer(ARGV.fetch(13)),
    "startedAt" => ARGV.fetch(1),
    "finishedAt" => ARGV.fetch(2),
    "durationSeconds" => Integer(ARGV.fetch(3)),
    "unitGateStatus" => Integer(ARGV.fetch(5)),
    "coverageExportStatus" => Integer(ARGV.fetch(6)),
    "coverageExported" => ARGV.fetch(7) == "true",
    "xcodeVersionFile" => "xcode-version.txt",
    "swiftVersionFile" => "swift-version.txt",
    "resultBundle" => "unit/MavioTests/MavioTests.xcresult",
    "coverageJson" => "artifacts/app-coverage.json",
    "coverageText" => "artifacts/app-coverage.txt",
    "summaryJson" => "artifacts/app-coverage-summary.json",
    "summaryText" => "artifacts/app-coverage-summary.txt",
    "thresholdEnforced" => false
  }
  File.write(ARGV.fetch(4), "#{JSON.pretty_generate(metadata)}\n")
' "$head_commit" "$started_at" "$finished_at" "$duration_seconds" "$METADATA_JSON" \
  "$unit_gate_status" "$coverage_export_status" "$coverage_exported" "$PROVENANCE_MANIFEST" \
  "$provenance_status" "$provenance_stable" "$evidence_accepted" \
  "$inventory_source_fingerprint" "$canonical_deterministic_count"
{
  printf "finishedAt=%s\n" "$finished_at"
  printf "durationSeconds=%s\n" "$duration_seconds"
  printf "unitGateStatus=%s\n" "$unit_gate_status"
  printf "coverageExportStatus=%s\n" "$coverage_export_status"
  printf "coverageExported=%s\n" "$coverage_exported"
  printf "provenanceStatus=%s\n" "$provenance_status"
  printf "provenanceStable=%s\n" "$provenance_stable"
  printf "evidenceAccepted=%s\n" "$evidence_accepted"
  printf "thresholdEnforced=false\n"
} >>"$METADATA_TEXT"

if [[ "$coverage_export_status" -eq 0 ]]; then
  printf "\n== App coverage baseline ==\n"
  cat "$SUMMARY_TEXT"
fi
printf "Artifacts: %s\n" "$ARTIFACT_DIR"

if [[ "$unit_gate_status" -ne 0 ]]; then
  printf "error: canonical App unit gate failed with status %s; coverage is diagnostic only\n" "$unit_gate_status" >&2
  exit "$unit_gate_status"
fi
if [[ "$provenance_status" -ne 0 ]]; then
  printf "error: relevant worktree changed during the canonical App unit gate; coverage evidence is diagnostic only\n" >&2
  exit "$provenance_status"
fi
if [[ "$coverage_export_status" -ne 0 ]]; then
  printf "error: App coverage export failed with status %s\n" "$coverage_export_status" >&2
  exit "$coverage_export_status"
fi
