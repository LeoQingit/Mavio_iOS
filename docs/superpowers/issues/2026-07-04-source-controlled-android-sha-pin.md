# Source-Controlled Android SHA Pin

Status: blocked-needs-repo-governance-decision

## What to build

Replace mutable GitHub repository-variable Android SHA selection with a source-controlled pin, such as a tracked pin file or gitlink/submodule-style pointer.

## Acceptance criteria

- [ ] Re-running the same iOS commit cannot silently test a different Android commit.
- [ ] Workflows still validate the Android checkout as a full commit SHA.
- [ ] Cross-repo update workflow is documented.

## Blocked by

Repository governance decision for how the iOS repo should publish and review Android pin updates.

