# P0-03g — Bind coverage provenance to runtime truth documents

Status: backlog-non-blocking

Label: `ready-for-agent`

Parent: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-03f-runtime-discovery-count-binding.md`

## Problem

Accepted coverage evidence is bound to application, test, package, workflow, and
runner inputs, but its worktree provenance scope does not include the two fixed
documents that define the validated runtime inventory:

- `docs/app-automation-test-inventory.json`
- `docs/app-automation-test-plan.md`

The coverage metadata also does not retain the inventory `sourceFingerprint` and
canonical deterministic count that the canonical runner validated.

## Public seams

- `Scripts/capture-worktree-provenance.rb` capture, validate, and compare CLI.
- `Scripts/run-app-coverage.sh` retained manifests and `artifacts/metadata.json`.

## Acceptance criteria

- The canonical provenance scope includes exactly the two runtime-truth document
  paths above, not the whole `docs/` tree.
- Each truth document must be a non-ignored ordinary file, never a missing
  entry, symlink, directory, device, or other special type.
- The truth documents' repository-relative path, type, executable mode, and SHA-256
  content hash participate in the manifest schema, digest, validation, and stale
  comparison.
- Changing either document makes an older manifest fail `--validate`; different
  pre/post manifests fail `--compare`.
- Coverage metadata records the fixed inventory evidence path, its validated
  64-lowercase-hex `sourceFingerprint`, and its nonnegative
  `canonicalDeterministicCount`.
- Malformed inventory metadata or a value inconsistent with the validated plan is
  rejected fail closed.
- Fake canonical runs that mutate the plan or inventory during execution return
  nonzero, retain diagnostic coverage, and emit `evidenceAccepted=false`.
- Existing runtime count verification remains owned by P0-03f; this ticket does not
  change its branch verifier or count enforcement.

## TDD and verification

- Add one failing public-seam probe before each implementation slice.
- Run provenance and coverage probes with seeds 17, 31415, and 65535.
- Run Ruby/Bash syntax checks and the live plan/provenance validators.
- Stop at `ready-review`; independent Standards and Spec review are required before
  completion.

## Implementation evidence

TDD RED established the missing contract at both public seams:

- provenance: 16 runs / 114 assertions, 5 failures and 1 error before the truth
  documents entered the canonical scope and fail-closed type policy;
- coverage: metadata field assertions and plan/inventory drift probes failed before
  the collector bound accepted evidence to those runtime inputs;
- an additional focused RED proved an untracked but non-ignored ordinary truth
  document must still be hashed, which is required while introducing the new files
  before commit.

GREEN now:

- adds only the two fixed truth-document paths to the canonical provenance scope;
- rejects missing, symlink, directory/special, and ignored truth documents;
- requires each manifest to contain exactly one ordinary-file entry for each truth
  document, with the existing strict path/mode/SHA-256 schema and digest checks;
- makes changes to either document fail stale `--validate` and pre/post `--compare`;
- writes `inventoryEvidencePath`, `inventorySourceFingerprint`, and
  `canonicalDeterministicCount` to JSON/text metadata after the canonical inventory
  preflight and strict inventory/plan metadata checks;
- keeps xccov diagnostics while plan or inventory drift forces
  `provenanceStable=false` and `evidenceAccepted=false`.

Final verification:

- `capture-worktree-provenance-tests.rb`: 17 runs / 155 assertions, PASS for seeds
  17, 31415, and 65535;
- `run-app-coverage-tests.rb`: 21 runs / 148 assertions, PASS for the same three
  seeds;
- live plan validator: PASS with refreshed source fingerprint
  `4b66c112879ece4c59403954c6ce8f9b5442d6189b443a3593cf19dee47ef85a`;
- live current-worktree capture, `--validate`, recapture, and `--compare`: PASS;
- Ruby/Bash syntax and scoped `git diff --check`: PASS.

The parent P0-03 ticket owns the final accepted full coverage run. This ticket does
not change P0-03f runtime-count enforcement or the branch verifier.

## User freeze

The user froze further P0 defensive expansion after the first Standards review.
The partially started remediation was fully rolled back to the last stable
ready-review implementation. The practical 03g contract remains in place: the two
fixed truth documents are in provenance scope, their metadata fields are retained,
and persistent runtime drift rejects accepted evidence.

The following theoretical hardening findings remain intentionally deferred and do
not block practical P0 acceptance:

- binding metadata parsing to the exact retained-manifest byte snapshot across a
  transient B→A restore;
- single-FD `O_NOFOLLOW` reads across classification and hashing;
- validator rejection of recomputed manifests containing schema-valid entries
  outside canonical scope or inside excluded paths.

Frozen-state verification on seed 17:

- provenance: 17 runs / 155 assertions, PASS;
- coverage runner: 21 runs / 148 assertions, PASS;
- Ruby/Bash syntax and scoped diff check: PASS.
