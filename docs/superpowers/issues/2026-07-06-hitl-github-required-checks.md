# HITL GitHub Required Checks

Status: ready-for-human
Label: ready-for-human

## What to decide

Repository owners must configure GitHub rulesets or equivalent protection for the iOS app, Android app, and standalone Android network repositories so the network release gates are actually enforced before merge/release.

## Acceptance criteria

- [ ] The iOS main branch requires the network unit/config gates that are intended to block release regressions.
- [ ] The Android app main branch requires its network module and app-networking gates.
- [ ] The standalone Android network main branch requires its own local unit/config gates when direct changes are allowed.
- [ ] Required checks are configured by stable job names, not by branch-local convention.
- [ ] A repository owner records screenshots or GitHub settings references outside this source tree.

## Blocked by

Human repository-admin access.

