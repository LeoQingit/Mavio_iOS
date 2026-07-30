# P0-03c App Merge Gate And CODEOWNERS Trust Root

Status: complete-for-repo

## What to build

Make the App deterministic unit and coverage jobs mandatory ordinary pull-request merge signals, and protect every App automation trust-root file with CODEOWNERS. Administrator enforcement, emergency paths, and configured ruleset bypass actors are outside this ticket.

## Acceptance criteria

- [x] `LeoQingit/Mavio_iOS/main` branch-protection verification requires the GitHub Actions contexts `App deterministic unit gate` and `App coverage baseline`.
- [x] The verifier remains read-only and fails closed when remote protection, required contexts, up-to-date-branch policy, CODEOWNERS review, or remote CODEOWNERS coverage is missing.
- [x] App canonical runners, evidence parsers, policy validators, inventory evidence, and the App automation plan are owned by the trusted code owner.
- [x] A fail-closed probe detects deletion, override, or an added untrusted co-owner for every required App automation CODEOWNERS entry.
- [x] The review index distinguishes repository policy from remotely enforced state and records a clear HITL blocker when the remote settings are absent.
- [x] Static tests and read-only remote verification are recorded below.

## Test seams

- Local public seam: `Scripts/validate-app-unit-workflow.rb` and the branch-protection verifier probes reject policy drift.
- Remote public seam: `Scripts/verify-branch-protection.sh` reads GitHub branch/ruleset/CODEOWNERS state and returns nonzero unless the complete ordinary pull-request policy is already enforced.

## Blocked by

None for repository implementation. Remote enforcement may require a repository owner and is recorded as HITL rather than changed by this ticket.

## Verification

- `ruby Scripts/validate-app-unit-workflow-tests.rb` — PASS, 8 runs / 26 assertions.
- `ruby --disable=gems Scripts/validate-app-unit-workflow.rb` — PASS.
- `ruby Scripts/capture-worktree-provenance-tests.rb` — PASS at seeds 17,
  31415, and 65535; each run completed 10 runs / 96 assertions.
- `ruby Scripts/run-app-coverage-tests.rb` — PASS at seeds 17, 31415, and
  65535; each run completed 8 runs / 44 assertions.
- `bash Scripts/verify-branch-protection-tests.sh` — PASS. The probes cover required App contexts, GitHub Actions source binding, up-to-date branches, CODEOWNERS review, local and remote trust-root ownership, official ruleset summary/detail responses, and reject write-capable GitHub API operations. Each of the 17 App automation trust-root entries is tested for deletion, effective-rule override, and an untrusted extra owner. A synthetic new direct canonical-runner dependency also fails until CODEOWNERS covers it.
- `bash Scripts/verify-branch-protection.sh --local-codeowners-only` — PASS.
- `bash -n Scripts/verify-branch-protection.sh Scripts/verify-branch-protection-tests.sh` — PASS.
- `ruby Scripts/validate-app-automation-plan-tests.rb` — PASS.
- `ruby -c Scripts/validate-network-ci-config.rb` and its targeted ruleset
  source-shape probe — PASS. The network validator now binds to summary-list,
  per-ID detail, and detail-level active branch checks rather than the removed
  summary-only jq expression.
- `git diff --check -- <P0-03c files>` — PASS.

TDD RED evidence covered the formerly accepted missing provenance owners, untrusted
co-owner, newly referenced runner helper, official ruleset summary without embedded
rules, excluded-main glob, disabled detail, denied-list error propagation, and a
single-level `*` rule masquerading as recursive `/**` ownership. It also covered
the stale network-validator assertion that rejected the corrected summary/detail
implementation. The GREEN probes above lock each boundary fail closed.

## HITL blocker

The 2026-07-23 read-only `bash Scripts/verify-branch-protection.sh` run failed with:

```text
error: LeoQingit/Mavio_iOS/main is missing required GitHub Actions check App deterministic unit gate with up-to-date branch protection
```

A separate read-only query returned classic branch protection `require_code_owner_reviews=false`; no active `main` ruleset supplied CODEOWNERS review. A repository owner must configure both App contexts, up-to-date-branch enforcement, and CODEOWNERS review for ordinary pull-request merges, then rerun the verifier. No remote mutation was attempted. Administrator enforcement and bypass-actor policy are not assessed by this ticket.

Repository implementation is complete, but remote enforcement is not complete.
This HITL requirement continues to block the P0-04 phase gate until the read-only
remote verifier succeeds.

## Independent review

- Final Spec review — PASS, no P0-P3 findings.
- Final Standards review — PASS, no P0-P3 findings.

The final rereview confirmed the matcher against GitHub's official CODEOWNERS
semantics: patterns containing `***` are invalid per the CODEOWNERS errors API
example, `docs/*`-style single-level patterns do not cover deeper descendants,
and supported `**` behavior remains protected by the probes. Repository work is
complete; the remote enforcement HITL blocker above remains unchanged.

Reopened after the P0-03 final Standards review found a GitHub CODEOWNERS
basename-pattern compatibility gap. The subsequent fixes and final independent
rereview supersede that historical result.

The reopened TDD cycle reproduced a false green from a trailing
`*.rb @OtherUser` rule. The shared local/remote matcher now follows GitHub's
basename behavior for patterns without a slash, preserves root anchoring for a
leading slash, treats directory basename patterns recursively, keeps last-match
precedence and sole-owner enforcement, matches dotfiles for global patterns, and
skips an unsupported escaped-leading-comment pattern. Adversarial probes cover
`*.rb`, `*.sh`, `*.json`, `Scripts`, `Scripts/`, `app-coverage/`,
`**/app-coverage/**`, `/Scripts/*.sh`, `/.github/CODEOWNERS`, a root-only
`/*.rb`, inline comments, escaped leading comments, and the same basename
override through mocked remote CODEOWNERS. Branch and local verifier probes
passed three consecutive times alongside workflow tests at seeds 17, 31415,
and 65535.

Reopened again after independent review demonstrated that recursive requirements
were checked only with synthetic paths, so a later exact rule for an existing
workflow or fixture file could override ownership without detection.

The new RED probes reproduced both the workflow and nested-fixture exact-override
false greens. The GREEN implementation enumerates tracked and non-ignored
untracked files below every iOS recursive trust-root prefix with NUL-delimited
`git ls-files`, then feeds those paths into the same local/remote effective-rule
and sole-owner evaluation as the synthetic top-level and nested probes. Fixtures
cover an existing workflow, a direct fixture, a deeply nested fixture, and a
newline-containing filename selected through a basename pattern. Derived and log
trees are not scanned because enumeration is limited to the declared recursive
trust-root prefixes. Seeds 17, 31415, and 65535 passed the provenance
(10 runs / 96 assertions), coverage runner (8 / 44), workflow (8 / 26),
branch-protection, and local CODEOWNERS suites.

Reopened after review found two remaining inventory boundaries: exact directory
requirements did not enumerate their current children, and remote verification
incorrectly reused the local checkout inventory instead of the protected
repository's `main` tree.

Reopened after review found that the remote CODEOWNERS content and `main` tree
were fetched through separate mutable branch reads, allowing a mixed-snapshot
TOCTOU false green, and that remote tree/blob schemas were not strict enough.

Reopened after review questioned consecutive-asterisk handling and found that
local/remote CODEOWNERS size limits were not enforced conservatively below
GitHub's 3 MB load limit. Follow-up against GitHub's official CODEOWNERS errors
example established that patterns containing `***` are invalid, rather than a
Git wildmatch extension.

The corrected probes skip invalid `***`, `****`, `a***b`, and
`Scripts/***/...` rules, while supported `**` positions retain recursive
behavior and a single-level `*` does not cover deeper descendants. Unsupported
negation, character classes, and escaped leading comments also remain skipped.
Local and decoded immutable-remote CODEOWNERS require a byte size strictly
below `3 * 1024 * 1024`; boundary probes accept 3 MiB minus one byte and reject
3 MiB. Remote ref, commit, tree, and blob JSON is streamed to temporary files
before Ruby parses it, so the size boundary is not passed through shell
arguments or environment variables.

Shared local/remote CODEOWNERS loading now rejects NUL and invalid UTF-8. The
local entry is accepted only when `File.lstat` reports a regular, non-symlink
file, and the selected remote tree entry accepts only regular blob modes
`100644` or `100755`, never symlink mode `120000`. After resolving immutable
`main`, remote verification also reads the official
`GET /repos/{repo}/codeowners/errors?ref={commitSHA}` endpoint at that exact
commit and requires a well-formed empty `errors` array. A denied request,
malformed response, nonempty errors, or ref drift fails closed.

The immutable remote snapshot now resolves `refs/heads/main` to a strict commit
SHA, resolves that commit to a strict tree SHA, reads the recursive tree by that
immutable SHA, selects CODEOWNERS by GitHub's `.github` / root / `docs`
precedence, and reads its content by the selected blob SHA. The tree inventory
and CODEOWNERS therefore come from one commit. Validation rejects mixed commit
payloads; missing or mismatched SHAs; truncated or malformed trees; invalid
blob/tree/commit mode pairs; leading/trailing slash, empty, dot, dot-dot,
duplicate, or NUL paths; and blob SHA, Git content hash, encoding, base64, NUL,
or UTF-8 mismatches. Mocked GitHub API auditing confirms all calls remain GET
only and no mutable contents endpoint is used. Seeds 17, 31415, and 65535 again
passed provenance (10 / 96), coverage runner (8 / 44), workflow (8 / 26),
branch-protection, and local CODEOWNERS suites; policy, plan-validator probes,
syntax, and scoped diff checks passed.

The latest RED probes reproduced a concrete child override below
`Tools/MavioBackendSmoke`, a remote-only iOS workflow override, and an Android
source-child override. The GREEN implementation includes actual children below
local directory requirements and obtains a separate NUL-delimited inventory for
each remote repository through the read-only
`GET /repos/{repo}/git/trees/{treeSHA}?recursive=1` endpoint. Remote trees must parse,
must report `truncated=false`, and may contribute only validated blob/symlink
paths with ordinary Git modes; denied, truncated, and malformed responses fail
closed. Local and remote inventories feed the same last-match and sole-owner
evaluation. Seeds 17, 31415, and 65535 again passed provenance (10 / 96),
coverage runner (8 / 44), workflow (8 / 26), branch-protection, and local
CODEOWNERS suites; policy, plan-validator probes, syntax, and scoped diff checks
also passed.

## Integration handoff

`ruby --disable=gems Scripts/validate-app-automation-plan.rb` correctly reports a source-fingerprint mismatch after these trust-root policy changes. P0-03 must refresh structured discovery evidence once all blocker changes are integrated; this ticket does not modify inventory/provenance evidence.

The full network CI validator remains independently blocked before this ticket's
source-shape assertion because the local `mavio_android` checkout HEAD
`5b7a5a74bb60a362fcf45fc5aebd9c3334e7ce1a` differs from the source-controlled
pin `d6bb3c75933b354d26ed42d75ce66a10358297f8`. This ticket does not change that
unrelated sibling checkout or pin.
