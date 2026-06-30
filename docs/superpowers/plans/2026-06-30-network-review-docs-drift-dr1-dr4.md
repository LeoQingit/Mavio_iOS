# Network Review Docs Drift DR1-DR4 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reconcile network review documentation so resolved DR1-DR4 findings are not presented as active runtime gaps.

**Architecture:** This is a documentation-only reconciliation. The review README remains the current entrypoint; older review/checklist documents remain historical records with explicit 2026-06-30 current-state overrides.

**Tech Stack:** Markdown documentation, local markdown issue tracker, `git diff --check`.

---

### Task 1: Reconcile DR1-DR4 Documentation

**Files:**
- Create: `docs/superpowers/issues/2026-06-30-network-review-docs-drift-dr1-dr4.md`
- Modify: `docs/network-review/README.md`
- Modify: `docs/network-review/2026-06-28-three-round-network-review.md`
- Modify: `docs/network-review/2026-06-28-missing-test-checklist.md`

- [x] **Step 1: Verify the current runtime facts**

Run:

```bash
rg -n "UploadURLValidator|uploadOptimized|largeFileUploadOptimized|nextDown|query-encoding|expectedIOS|expectedAndroid|platformDifferenceReason" Mavio Packages/MavioNetwork docs -g '*.swift' -g '*.md' -g '*.json'
```

Expected: output showing query fixture equality guards, upload timeout profile wiring, `Double(1.0).nextDown` upload-progress cap, and live `Mavio/Requests/UploadURLValidator.swift` references.

- [x] **Step 2: Add a local issue record**

Create `docs/superpowers/issues/2026-06-30-network-review-docs-drift-dr1-dr4.md` with acceptance criteria for README, historical review, checklist, deferral preservation, and `git diff --check`.

- [x] **Step 3: Update the network review README**

Record the current DR1-DR4 state:

```markdown
- DR1 query raw-byte parity is aligned.
- DR2 iOS upload progress intermediate `1.0` is fixed.
- DR3 upload long-timeout profiles are production-wired.
- DR4 `UploadURLValidator.swift` exists; SEC-F02 remains deferred as URL/port input-defense work.
```

Remove query raw-byte parity from the intentional deferrals list.

- [x] **Step 4: Update historical review/checklist notes**

Add 2026-06-30 current-state overrides to the three-round review and mark the query byte-equality checklist item complete. Preserve the original historical context instead of rewriting it as if it were authored after the fixes.

- [x] **Step 5: Verify markdown whitespace**

Run:

```bash
git diff --check
```

Expected: no output and exit code 0.
