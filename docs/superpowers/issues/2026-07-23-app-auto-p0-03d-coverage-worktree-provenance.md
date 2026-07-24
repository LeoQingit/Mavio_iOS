# Bind coverage evidence to the tested worktree

Status: complete
Labels: test-automation, ios, coverage
Priority: P0
Phase: P0
Parent: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

## Problem

The coverage collector records only `git rev-parse HEAD`. A dirty worktree can
therefore produce evidence whose recorded commit does not uniquely describe the
sources and tests that actually ran.

## Goal

Bind every coverage run to a stable, content-derived description of the relevant
checked-out worktree without leaking file contents or secret values.

## Scope

- Record `headCommit`, `worktreeDirty`, and a stable SHA-256 `worktreeDigest`.
- Cover relevant tracked, staged, unstaged, and non-ignored untracked files.
- Recursively cover checked-out dirty submodules, including `Packages/MavioNetwork`.
- Exclude Git internals, `.app-test-logs`, ignored files, and build-derived output.
- Preserve a machine-readable provenance manifest beside coverage metadata.
- Keep coverage collection fail closed if provenance cannot be captured.

## Confirmed test seam

`Scripts/run-app-coverage.sh` and its emitted `artifacts/metadata.json` /
`artifacts/worktree-provenance.json` are the public evidence boundary.

## TDD slices

1. A dirty tracked file must make metadata distinguish the run from clean `HEAD`.
2. Tracked, untracked, and checked-out submodule content changes must each change the
   digest; unchanged repeated captures must be identical.
3. Ignored and build-derived changes must not change the digest.
4. A provenance failure must keep the collector nonzero and must not start the unit
   gate.

## Acceptance criteria

- Temporary Git-repository probes demonstrate all TDD slices.
- No file contents or environment/secret values are printed.
- The manifest contains only auditable path/type/mode/content-digest metadata.
- The coverage collector references the manifest and provenance fields from
  `metadata.json`.
- Focused tests, Bash/Ruby syntax checks, and `git diff --check` pass.

## Verification

```bash
ruby Scripts/capture-worktree-provenance-tests.rb
ruby Scripts/run-app-coverage-tests.rb
bash -n Scripts/run-app-coverage.sh
ruby -c Scripts/capture-worktree-provenance.rb
git diff --check
```

## Implementation

- `Scripts/capture-worktree-provenance.rb` captures the fixed whole-App test/build
  scope with Git's tracked and non-ignored untracked file inventory. Each entry
  records only path, type, executable mode, and SHA-256; the sorted canonical entry
  list produces `worktreeDigest`.
- Gitlink entries preserve the expected commit and recursively capture the checked-out
  submodule's current commit, dirty state, entries, and digest. This covers the dirty
  `Packages/MavioNetwork` worktree without relying on the superproject gitlink alone.
- `.git`, all test-log roots, `.build` / `build`, `DerivedData`,
  `DerivedSources`, and `xcuserdata` components are excluded. Git's
  `--exclude-standard` excludes other ignored untracked files.
- `Scripts/run-app-coverage.sh` captures provenance before toolchain discovery or
  test execution, validates the complete manifest against a fresh canonical capture,
  and repeats capture/validation immediately after the canonical unit gate. Any HEAD,
  digest, dirty-state, entry, or manifest change rejects the evidence and keeps the
  collector nonzero.
- Coverage metadata schema version 2 retains the compatibility `commit` field and
  adds `headCommit`, `worktreeDirty`, `worktreeDigest`, and
  `worktreeProvenanceManifest`. It also records the post-gate manifest,
  `provenanceStatus`, `provenanceStable`, and `evidenceAccepted`. Both complete
  manifests remain under `artifacts/` for audit.
- A checked-out submodule is accepted only when its resolved Git top-level is exactly
  the gitlink directory and its absolute Git directory exists. Repository identities
  are tracked through recursion, with an eight-level depth guard. Only an absent
  gitlink path or a confirmed empty deinitialized directory is recorded as
  `notCheckedOut`; a non-empty directory without an independent Git identity, a
  symlink, a repository cycle, or depth overflow fails closed.
- The same tool strictly validates manifest schema, canonical scope/exclusions,
  recursively typed entries, paths, modes, object IDs and hashes, sorted uniqueness,
  and every recomputed digest. Validation against a repository also rejects a
  structurally valid but stale manifest.

## TDD evidence

- RED: provenance probes were 3/3 failing while the capture tool did not exist.
  Coverage-runner probes were 2/2 failing because dirty-worktree fields were absent
  and a missing provenance tool did not fail closed.
- GREEN: provenance probes pass with 10 runs / 96 assertions. They demonstrate stable
  repeated digests and independent digest changes for staged, unstaged, untracked,
  and recursively captured submodule content; ignored/build-derived content remains
  excluded and file contents never appear in the manifest. Empty deinitialized and
  two-level nested submodules cover valid recursion. Injected source after deinit,
  retained source with a broken `.git`, an ancestor cycle, and depth overflow all
  fail closed. Poison manifests
  cover malformed JSON, schema/scope/exclusion drift, invalid path/hash/mode,
  unsorted/duplicate entries, forged recomputed digests, recursive submodule fields,
  and stale worktrees.
- GREEN: coverage-runner probes pass with 8 runs / 44 assertions. They demonstrate
  accepted dirty evidence is bound to HEAD plus dirty state/digest/manifest, and both
  a missing provenance tool and a Git capture failure stop before the unit runner.
  Deterministic fake runners mutate a tracked source, add an untracked source, mutate
  submodule content, and advance HEAD; all four runs preserve diagnostic artifacts
  but reject evidence and exit nonzero.
- Three independent seeds (`17`, `31415`, `65535`) passed both suites. Bash syntax,
  Ruby syntax, and scoped `git diff --check` pass.
- A real-worktree capture completed successfully with 650 top-level entries,
  `worktreeDirty=true`, and a 64-character SHA-256 digest. The parent P0-03 ticket
  owns the final full coverage rerun because collector behavior and evidence changed.

## Final review

- Independent Spec review: PASS, no unresolved P0-P3 finding.
- Independent Standards review: PASS, no unresolved P0-P3 finding.
- Final provenance/validator regression: 10 runs / 96 assertions, PASS.
- Final coverage-runner regression: 8 runs / 44 assertions, PASS.
- Fixed seeds `17`, `31415`, and `65535`, Bash/Ruby syntax, real-worktree
  capture/validation, and scoped `git diff --check`: PASS.
